#!/usr/bin/env bash

set -euo pipefail

# camera_movie_renamer.sh
# A fast, safe movie file renamer powered by ExifTool.
# Renames common video formats using CreateDate (or robust fallbacks) to:
#   YYYY-MM-DD_HHMMSS[.subsec]_ext.ext
# Where ext is preserved from original file. Optionally does recursive search and backup.
#
# Requirements:
# - exiftool must be available in PATH
# - bash shell (macOS/Linux; on Windows use WSL or Git Bash)

VERSION="1.0"

SUPPORTED_EXT=(
  "MP4" "mp4" "M4V" "m4v" "MOV" "mov" "AVI" "avi" "MTS" "mts" "MXF" "mxf" "MPG" "mpg" "MPEG" "mpeg" "WMV" "wmv" "MKV" "mkv" "3GP" "3gp" "3G2" "3g2" "WEBM" "webm"
)

# Camera-generated sidecar files (auto-renamed with video)
SIDECAR_EXT=(
  "thm" "THM"           # Thumbnail images (Canon, Panasonic, etc.)
  "lrf" "LRF"           # Low-resolution proxy (Sony)
  "xml" "XML"           # Metadata (Canon, Panasonic, Sony)
  "xmp" "XMP"           # Adobe XMP metadata
  "sidecar" "SIDECAR"   # Blackmagic RAW metadata
  "bim" "BIM"           # Clip metadata
  "modd" "MODD"         # Metadata (JVC)
)

DRY_RUN=false
RECURSIVE=false
MAKE_BACKUP=true
BACKUP_DIR=""
FALLBACK_MODE="filesystem"   # choices: filesystem, now, skip, review
INCLUDE_SUBSECONDS=false
INTERACTIVE=true
CATEGORY="Fam"               # default category
EVENT=""                     # event descriptor (required in CLI mode)

print_help() {
  cat <<EOF
Camera Movie Re-namer v${VERSION}

Usage:
  Interactive mode (default): ./camera_movie_renamer.sh
  Command line mode:          ./camera_movie_renamer.sh [OPTIONS]

Options:
  -e, --event EVENT         Event descriptor (1-3 words, no spaces, max 12 chars) [optional]
  -c, --category CATEGORY   Category prefix (e.g., Fam, Street, Art) [default: Fam]
  -r, --recursive           Process subdirectories recursively
  -n, --no-backup           Do not create backup copies
  -b, --backup-dir DIR      Custom backup directory (default: auto timestamp)
  -f, --fallback MODE       When CreateDate missing: filesystem | now | skip | review (default: filesystem)
  -S, --no-subsec           Do not include subseconds in output filename (default: off)
  -d, --dry-run             Show what would happen without changing files
  -i, --interactive         Force interactive mode (default when no options given)
  -h, --help                Show this help

Note: Any command line option disables interactive mode unless -i is specified.

Behavior:
  - Renames video files to: YYYY-MM-DD_HHMMSS[_Category-Event][-counter].ext using CreateDate.
  - Event/Category are optional - if omitted, uses simple YYYY-MM-DD_HHMMSS.ext format
  - If CreateDate missing, fallback controlled by --fallback.
  - Keeps original extension; automatically handles camera-generated sidecars.
  - Supported sidecars: .thm, .lrf, .xml, .xmp, .sidecar, .bim, .modd
  - Backup (copy) original files and sidecars to backup folder before renaming unless disabled.
  - In interactive mode, backup shows a live percentage progress.

Examples:
  ./camera_movie_renamer.sh -e "Vacation2024"
  ./camera_movie_renamer.sh -e "Wedding" -c "Art" -r
  ./camera_movie_renamer.sh --event "Birthday" --category "Fam" --fallback now --dry-run
  ./camera_movie_renamer.sh --no-backup --recursive   (simple timestamp format)
  ./camera_movie_renamer.sh -d -n -f skip              (no event, dry-run)
EOF
}

require_tools() {
  if ! command -v exiftool >/dev/null 2>&1; then
    echo "Error: exiftool not found in PATH" >&2
    exit 1
  fi
}

validate_event() {
  local event="$1"
  # Empty event is now allowed (for simple timestamp-only renaming)
  if [[ -z "$event" ]]; then
    return 0
  fi
  if [[ ${#event} -gt 12 ]]; then
    echo "Error: Event must be 12 characters or less (got: ${#event})" >&2
    return 1
  fi
  if [[ "$event" =~ [[:space:]] ]]; then
    echo "Error: Event cannot contain spaces. Use dashes or underscores instead." >&2
    return 1
  fi
  # Check for 1-3 words separated by dashes or underscores
  local word_count=$(echo "$event" | tr -- '-_' '\n' | wc -l)
  if [[ $word_count -gt 3 ]]; then
    echo "Error: Event should be 1-3 words (got: $word_count)" >&2
    return 1
  fi
  return 0
}

timestamp() {
  date +"%Y%m%d_%H%M%S"
}

make_backup_dir() {
  if [[ -n "$BACKUP_DIR" ]]; then
    echo "$BACKUP_DIR"
    return
  fi
  echo "backup_$(timestamp)"
}

is_supported_ext() {
  local fname="$1"
  local ext
  ext="${fname##*.}"
  for e in "${SUPPORTED_EXT[@]}"; do
    if [[ "$ext" == "$e" ]]; then
      return 0
    fi
  done
  return 1
}

gather_files() {
  if $RECURSIVE; then
    # Build find predicates for each supported extension
    local predicates=()
    for ext in "${SUPPORTED_EXT[@]}"; do
      predicates+=(-iname "*.${ext}" -o)
    done
    # Remove the last -o
    unset 'predicates[-1]'
    find . -type f \( "${predicates[@]}" \)
  else
    # shellcheck disable=SC2010
    ls -1 | while read -r f; do
      [[ -f "$f" ]] || continue
      is_supported_ext "$f" && printf '%s\n' "$f"
    done
  fi
}

# Build ExifTool date expression with fallbacks
# Returns two values via echo: -d format and tag expression
build_date_expression() {
  local fmt
  if $INCLUDE_SUBSECONDS; then
    fmt='%Y-%m-%d_%H%M%S%.3f'
  else
    fmt='%Y-%m-%d_%H%M%S'
  fi

  # Prefer CreateDate, fallback to MediaCreateDate, TrackCreateDate, ModifyDate
  # Many video files use QuickTime:CreateDate or similar tags
  local expr
  expr='${CreateDate;}${MediaCreateDate;}${TrackCreateDate;}${ModifyDate;}'
  
  # Build the complete filename pattern with category and event (if provided)
  local suffix=""
  if [[ -n "$EVENT" ]]; then
    suffix="_${CATEGORY}-${EVENT}"
  fi
  echo "$fmt|$expr|$suffix"
}

# Interactive prompts
prompt_yes_no() {
  local prompt="$1" default_yes="$2"
  local yn
  while true; do
    if [[ "$default_yes" == "yes" ]]; then
      read -r -p "$prompt [Y/n]: " yn || yn=""
      yn=${yn:-Y}
    else
      read -r -p "$prompt [y/N]: " yn || yn=""
      yn=${yn:-N}
    fi
    case "$yn" in
      [Yy]*) echo yes; return 0 ;;
      [Nn]*) echo no; return 0 ;;
      *) echo "Please answer y or n." ;;
    esac
  done
}

interactive_configure() {
  echo "Interactive mode: configure options"

  # Recursive
  if [[ "$(prompt_yes_no "Process subdirectories recursively?" no)" == yes ]]; then
    RECURSIVE=true
  else
    RECURSIVE=false
  fi

  # Backup
  if [[ "$(prompt_yes_no "Create backup copies before renaming?" yes)" == yes ]]; then
    MAKE_BACKUP=true
    read -r -p "Custom backup directory (leave empty for auto): " BACKUP_DIR || BACKUP_DIR=""
  else
    MAKE_BACKUP=false
    BACKUP_DIR=""
  fi

  # Fallback mode
  echo "Choose fallback when metadata CreateDate is missing:"
  echo "  1) filesystem (use file modification time)"
  echo "  2) now (use current time)"
  echo "  3) skip (leave file unchanged)"
  echo "  4) review (move to review folder for manual handling)"
  local choice
  while true; do
    read -r -p "Enter 1/2/3/4 [default 1]: " choice || choice=""
    choice=${choice:-1}
    case "$choice" in
      1) FALLBACK_MODE="filesystem"; break ;;
      2) FALLBACK_MODE="now"; break ;;
      3) FALLBACK_MODE="skip"; break ;;
      4) FALLBACK_MODE="review"; break ;;
      *) echo "Invalid choice. Enter 1, 2, 3, or 4." ;;
    esac
  done

  # Category and Event
  echo ""
  if [[ "$(prompt_yes_no "Add category and event to filenames?" yes)" == yes ]]; then
    read -r -p "Category (e.g., Fam, Street, Art) [default: Fam]: " CATEGORY || CATEGORY="Fam"
    CATEGORY=${CATEGORY:-Fam}
    
    echo ""
    while true; do
      read -r -p "Event descriptor (1-3 words, no spaces, max 12 chars): " EVENT || EVENT=""
      if validate_event "$EVENT"; then
        break
      fi
    done
  else
    # Skip category/event - use simple timestamp format
    EVENT=""
  fi

  # Subseconds
  if [[ "$(prompt_yes_no "Include subseconds in filename?" no)" == yes ]]; then
    INCLUDE_SUBSECONDS=true
  else
    INCLUDE_SUBSECONDS=false
  fi

  # Dry-run
  if [[ "$(prompt_yes_no "Dry-run (preview only, no changes)?" no)" == yes ]]; then
    DRY_RUN=true
  else
    DRY_RUN=false
  fi
}

# Byte-size helper (cross-platform stat)
get_file_size_bytes() {
  local file="$1"
  if [[ "$OSTYPE" == darwin* ]]; then
    stat -f %z "$file"
  else
    stat -c %s "$file"
  fi
}

compute_total_bytes() {
  local -n arr_ref=$1
  local total=0 sz
  for f in "${arr_ref[@]}"; do
    if [[ -f "$f" ]]; then
      sz=$(get_file_size_bytes "$f" || echo 0)
      total=$(( total + sz ))
    fi
  done
  echo "$total"
}

backup_with_progress() {
  local -n arr_ref=$1
  local backup_root="$2"
  local total_bytes copied_bytes count total_count percent sz idx
  total_bytes=$(compute_total_bytes arr_ref)
  copied_bytes=0
  total_count=${#arr_ref[@]}
  idx=0
  for f in "${arr_ref[@]}"; do
    idx=$((idx+1))
    sz=$(get_file_size_bytes "$f" || echo 0)
    # perform copy
    safe_copy "$f" "$backup_root"
    copied_bytes=$(( copied_bytes + sz ))
    if [[ "$total_bytes" -gt 0 ]]; then
      percent=$(( copied_bytes * 100 / total_bytes ))
    else
      percent=$(( idx * 100 / total_count ))
    fi
    printf "\rBacking up: %3d%% (%d/%d files)" "$percent" "$idx" "$total_count"
  done
  printf "\n"
}

# Spinner utilities
_spinner_pid=""
start_spinner() {
  local msg="$1"
  local chars='|/-\\'
  printf "%s... " "$msg"
  (
    i=0
    while :; do
      i=$(((i+1)%4))
      printf "\r%s... %s" "$msg" "${chars:$i:1}"
      sleep 0.1
    done
  ) &
  _spinner_pid=$!
}

stop_spinner() {
  local status=$1
  if [[ -n "$_spinner_pid" ]]; then
    kill "$_spinner_pid" >/dev/null 2>&1 || true
    wait "$_spinner_pid" 2>/dev/null || true
    _spinner_pid=""
  fi
  if [[ "$status" -eq 0 ]]; then
    printf "\r%-60s\r" "" # clear line
  else
    printf "\r%-60s\r" "" # clear line
  fi
}

run_with_spinner() {
  local msg="$1"; shift
  start_spinner "$msg"
  "$@"
  local rc=$?
  stop_spinner $rc
  return $rc
}

# Determine fallback date string when metadata is missing
derive_fallback_datetime() {
  local file="$1"
  case "$FALLBACK_MODE" in
    filesystem)
      # Use file mtime from stat
      if [[ "$OSTYPE" == darwin* ]]; then
        # macOS stat format
        date -r "$(stat -f %m "$file")" +"%Y-%m-%d_%H%M%S"
      else
        date -d "@$(stat -c %Y "$file")" +"%Y-%m-%d_%H%M%S"
      fi
      ;;
    now)
      date +"%Y-%m-%d_%H%M%S"
      ;;
    skip)
      echo ""
      ;;
    review)
      echo ""
      ;;
    *)
      echo "";;
  esac
}

safe_move() {
  local src="$1" dest="$2"
  if $DRY_RUN; then
    echo "DRY-RUN mv -- '$src' '$dest'"
  else
    mv -- "$src" "$dest"
  fi
}

# Find and rename all sidecar files if they exist
rename_sidecar_files() {
  local old_video="$1" new_video="$2"
  local old_dir old_base new_dir new_base
  old_dir="$(dirname -- "$old_video")"
  old_base="$(basename -- "$old_video")"
  new_dir="$(dirname -- "$new_video")"
  new_base="$(basename -- "$new_video")"
  
  # Check for all sidecar types with same base name
  local old_base_noext="${old_base%.*}"
  local new_base_noext="${new_base%.*}"
  local found=0
  
  for sidecar_ext in "${SIDECAR_EXT[@]}"; do
    local old_sidecar="$old_dir/${old_base_noext}.${sidecar_ext}"
    if [[ -f "$old_sidecar" ]]; then
      local new_sidecar="$new_dir/${new_base_noext}.${sidecar_ext}"
      safe_move "$old_sidecar" "$new_sidecar"
      echo "  Renamed sidecar: $(basename "$old_sidecar") -> $(basename "$new_sidecar")"
      found=$((found+1))
    fi
  done
  
  return 0
}

safe_copy() {
  local src="$1" dest="$2"
  if $DRY_RUN; then
    echo "DRY-RUN cp --parents -- '$src' '$dest'"
  else
    mkdir -p "$(dirname "$dest/$src")"
    cp --parents -- "$src" "$dest"
  fi
}

perform_backup() {
  local file="$1" backup_root="$2"
  [[ $MAKE_BACKUP == true ]] || return 0
  safe_copy "$file" "$backup_root"
  
  # Also backup all sidecar files if they exist
  local dir base base_noext
  dir="$(dirname -- "$file")"
  base="$(basename -- "$file")"
  base_noext="${base%.*}"
  
  for sidecar_ext in "${SIDECAR_EXT[@]}"; do
    local sidecar_file="$dir/${base_noext}.${sidecar_ext}"
    if [[ -f "$sidecar_file" ]]; then
      safe_copy "$sidecar_file" "$backup_root"
    fi
  done
}

unique_target_name() {
  local target="$1"
  if [[ ! -e "$target" ]]; then
    echo "$target"
    return
  fi
  local base ext dir n
  dir="$(dirname -- "$target")"
  base="$(basename -- "$target")"
  ext="${base##*.}"
  base="${base%.*}"
  n=1
  while :; do
    local cand="$dir/${base}-${n}.${ext}"
    if [[ ! -e "$cand" ]]; then
      echo "$cand"
      return
    fi
    n=$((n+1))
  done
}

rename_with_exiftool() {
  local files=("$@")
  [[ ${#files[@]} -gt 0 ]] || return 0

  IFS='|' read -r date_fmt tag_expr suffix < <(build_date_expression)

  # Build exiftool args. We use -fileorder to have deterministic processing by CreateDate
  # We preserve extension via .%e and only set name when the tag expression has value.
  # The suffix includes category and event
  local cmd=(
    exiftool
    -m -overwrite_original_in_place
    -fileOrder CreateDate,MediaCreateDate,TrackCreateDate,ModifyDate
    -d "$date_fmt"
    "-FileName<${tag_expr}${suffix}.%e"
    -ext '*' # will still filter by provided files list
  )

  # Run exiftool limited to our files, capturing output for summary
  EXIFTOOL_OUTPUT="$(mktemp -t exiftool_out.XXXXXX 2>/dev/null || mktemp)"
  
  if $DRY_RUN; then
    # In dry-run mode, just check which files have metadata without renaming
    # Use -p to print the DateTimeOriginal without modifying files
    exiftool -p '$DateTimeOriginal' -- "${files[@]}" >"$EXIFTOOL_OUTPUT" 2>&1 || true
    # Don't echo here, just let the function return 0 for count
  elif $INTERACTIVE; then
    run_with_spinner "Renaming with ExifTool" "${cmd[@]}" -- "${files[@]}" >"$EXIFTOOL_OUTPUT" 2>&1 || true
  else
    "${cmd[@]}" -- "${files[@]}" >"$EXIFTOOL_OUTPUT" 2>&1 || true
  fi
  
  # Extract count from exiftool output "X image files updated"
  local exif_count
  exif_count=$(grep -oP '\d+(?= image files? updated)' "$EXIFTOOL_OUTPUT" 2>/dev/null | head -1 || echo 0)
  echo "${exif_count:-0}"
}

main() {
  local args=("$@")
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -e|--event) 
        EVENT="$2"
        if ! validate_event "$EVENT"; then
          exit 2
        fi
        INTERACTIVE=false
        shift 2 ;;
      -c|--category) CATEGORY="$2"; INTERACTIVE=false; shift 2 ;;
      -r|--recursive) RECURSIVE=true; INTERACTIVE=false; shift ;;
      -n|--no-backup) MAKE_BACKUP=false; INTERACTIVE=false; shift ;;
      -b|--backup-dir) BACKUP_DIR="$2"; INTERACTIVE=false; shift 2 ;;
      -f|--fallback)
        case "$2" in
          filesystem|now|skip|review) FALLBACK_MODE="$2" ;;
          *) echo "Invalid fallback mode: $2" >&2; exit 2 ;;
        esac
        INTERACTIVE=false
        shift 2 ;;
      -S|--no-subsec) INCLUDE_SUBSECONDS=false; INTERACTIVE=false; shift ;;
      -d|--dry-run) DRY_RUN=true; INTERACTIVE=false; shift ;;
      -i|--interactive) INTERACTIVE=true; shift ;;
      -h|--help) print_help; exit 0 ;;
      *) echo "Unknown option: $1" >&2; print_help; exit 2 ;;
    esac
  done

  if $INTERACTIVE; then
    interactive_configure
  fi
  
  # Event is now optional - if not provided, use simple timestamp format

  require_tools

  # Print header
  echo "========================================"
  echo "      Camera Movie Re-namer v${VERSION}"
  echo "         Author: Jason K. Martin"
  echo "            Date: $(date +%Y-%m-%d)"
  echo "========================================"
  echo

  echo "Starting movie rename process on $(date)"
  echo

  # Collect files
  mapfile -t files < <(gather_files)
  if [[ ${#files[@]} -eq 0 ]]; then
    echo "No supported video files found." >&2
    exit 0
  fi

  echo "Found ${#files[@]} video files to process"
  echo

  # Prepare backup directory
  local backup_root=""
  if $MAKE_BACKUP; then
    backup_root="$(make_backup_dir)"
    if $DRY_RUN; then
      echo "DRY-RUN would create backup at '$backup_root'"
    else
      mkdir -p "$backup_root"
    fi
  fi

  # Backup first
  if $MAKE_BACKUP; then
    if $INTERACTIVE && ! $DRY_RUN; then
      backup_with_progress files "$backup_root"
    else
      for f in "${files[@]}"; do
        perform_backup "$f" "$backup_root"
      done
    fi
  fi

  # First attempt: rename via metadata
  local count_exiftool
  # Store original filenames before ExifTool renames them
  local -A original_files
  for f in "${files[@]}"; do
    original_files["$f"]=1
  done
  
  count_exiftool=$(rename_with_exiftool "${files[@]}")

  # Handle .thm sidecars for files renamed by ExifTool
  # Find newly renamed files and their corresponding THM files
  for orig in "${files[@]}"; do
    if [[ -f "$orig" ]]; then
      # File still exists with old name, not renamed by exiftool
      continue
    fi
    # File was renamed - find the new name by looking for pattern-matching files
    local dir ext base_noext
    dir="$(dirname -- "$orig")"
    ext="${orig##*.}"
    base_noext="$(basename -- "$orig" ".$ext")"
    
    # Look for all sidecar types with old name and find corresponding new video file
    for sidecar_ext in "${SIDECAR_EXT[@]}"; do
      local old_sidecar="$dir/${base_noext}.${sidecar_ext}"
      if [[ -f "$old_sidecar" ]]; then
        # Find the new video file (pattern: YYYY-MM-DD_HHMMSS)
        local new_video=$(find "$dir" -maxdepth 1 -type f -iname "*.$ext" -newer "$old_sidecar" 2>/dev/null | head -1)
        if [[ -n "$new_video" && -f "$new_video" ]]; then
          local new_base_noext="$(basename -- "$new_video" ".$ext")"
          local new_sidecar="$dir/${new_base_noext}.${sidecar_ext}"
          safe_move "$old_sidecar" "$new_sidecar"
          echo "  Renamed sidecar: $(basename "$old_sidecar") -> $(basename "$new_sidecar")"
        fi
      fi
    done
  done

  # For files where CreateDate and fallbacks were missing, exiftool leaves them unchanged or renames incorrectly.
  # Re-scan the directory to find files that don't match our expected pattern.
  local remaining=()
  local count_fallback=0
  local count_skipped=0
  local count_review=0
  
  # Re-gather files from the directory (some may have been renamed by exiftool)
  mapfile -t current_files < <(gather_files)
  
  for f in "${current_files[@]}"; do
    # If filename does not match our expected pattern, it needs fallback processing
    # Pattern 1: YYYY-MM-DD_HHMMSS[_sss]_Category-Event[-counter].ext (with event)
    # Pattern 2: YYYY-MM-DD_HHMMSS[_sss][-counter].ext (without event)
    local basename="$(basename -- "$f")"
    if [[ ! "$basename" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{6}(_[0-9]{3})?(_[^_]+-[^.]+)?\..+$ ]]; then
      remaining+=("$f")
    fi
  done

  if [[ ${#remaining[@]} -gt 0 ]]; then
    # Create review folder if needed
    local review_folder=""
    if [[ "$FALLBACK_MODE" == "review" ]]; then
      review_folder="needs_review_$(date +%Y%m%d_%H%M%S)"
      if ! $DRY_RUN; then
        mkdir -p "$review_folder"
        echo "Created review folder: $review_folder"
      else
        echo "DRY-RUN would create review folder: $review_folder"
      fi
    fi
    
    for file in "${remaining[@]}"; do
      # Check if file still exists (it might have been renamed by exiftool or moved)
      if [[ ! -f "$file" ]]; then
        continue
      fi
      
      local dir base ext fb ts target
      dir="$(dirname -- "$file")"
      base="$(basename -- "$file")"
      ext="${base##*.}"
      fb="$(derive_fallback_datetime "$file")"
      
      if [[ -z "$fb" ]]; then
        if [[ "$FALLBACK_MODE" == "review" ]]; then
          # Move to review folder with sidecars
          local dest="$review_folder/$(basename -- "$file")"
          safe_move "$file" "$dest"
          echo "Moved to review: '$file' -> '$review_folder/'"
          
          # Move sidecars too
          local base_noext="${base%.*}"
          for sidecar_ext in "${SIDECAR_EXT[@]}"; do
            local sidecar_file="$dir/${base_noext}.${sidecar_ext}"
            if [[ -f "$sidecar_file" ]]; then
              safe_move "$sidecar_file" "$review_folder/$(basename -- "$sidecar_file")"
            fi
          done
          count_review=$((count_review+1))
        else
          # skip mode
          echo "Skipping '$file' (no metadata and fallback=skip)"
          count_skipped=$((count_skipped+1))
        fi
        continue
      fi
      
      if $INCLUDE_SUBSECONDS; then
        ts="${fb}_000"
      else
        ts="$fb"
      fi
      # Add category and event to filename (if EVENT is set)
      if [[ -n "$EVENT" ]]; then
        target="$dir/${ts}_${CATEGORY}-${EVENT}.${ext}"
      else
        target="$dir/${ts}.${ext}"
      fi
      target="$(unique_target_name "$target")"
      safe_move "$file" "$target"
      
      # Rename all sidecar files for fallback-renamed files
      rename_sidecar_files "$file" "$target"
      
      count_fallback=$((count_fallback+1))
    done
  fi

  # Print summary
  echo ""
  echo "==== Summary ===="
  echo "Total files scanned: ${#files[@]}"
  echo "Renamed by ExifTool: ${count_exiftool:-0}"
  echo "Renamed via fallback: $count_fallback"
  if [[ "$FALLBACK_MODE" == "review" && $count_review -gt 0 ]]; then
    echo "Moved to review folder (no metadata): $count_review"
  fi
  if [[ "$FALLBACK_MODE" == "skip" && $count_skipped -gt 0 ]]; then
    echo "Skipped (no metadata): $count_skipped"
  fi
  if [[ -n "${EXIFTOOL_OUTPUT:-}" && -f "${EXIFTOOL_OUTPUT:-}" ]]; then
    rm -f "$EXIFTOOL_OUTPUT"
  fi
  echo "Done."
}

main "$@"


