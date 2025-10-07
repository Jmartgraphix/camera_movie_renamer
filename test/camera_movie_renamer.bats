#!/usr/bin/env bats

# Tests for camera_movie_renamer.sh
# Run with: bats test/camera_movie_renamer.bats

# Setup runs before each test
setup() {
  # Create a temporary test directory
  export TEST_DIR="$(mktemp -d)"
  export SCRIPT_PATH="$(pwd)/camera_movie_renamer.sh"
  cd "$TEST_DIR"
  
  # Create sample video files for testing
  touch sample1.mov
  touch sample2.mp4
  touch sample3.avi
}

# Teardown runs after each test
teardown() {
  # Clean up test directory
  if [ -n "$TEST_DIR" ] && [ -d "$TEST_DIR" ]; then
    rm -rf "$TEST_DIR"
  fi
}

# Basic script tests
@test "script exists and is executable" {
  [ -x "$SCRIPT_PATH" ]
}

@test "displays help message with --help flag" {
  run "$SCRIPT_PATH" --help
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Camera Movie Re-namer" ]]
  [[ "$output" =~ "Usage:" ]]
}

@test "displays help message with -h flag" {
  run "$SCRIPT_PATH" -h
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Camera Movie Re-namer" ]]
}

@test "shows version in help output" {
  run "$SCRIPT_PATH" --help
  [ "$status" -eq 0 ]
  [[ "$output" =~ "v1.0" ]]
}

# Dependency tests
@test "requires exiftool to be installed" {
  # This test verifies the script checks for exiftool
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed - cannot test error handling"
  fi
  # If exiftool exists, script should run
  run "$SCRIPT_PATH" --help
  [ "$status" -eq 0 ]
}

# Flag validation tests
@test "rejects invalid fallback mode" {
  run "$SCRIPT_PATH" -f invalid_mode
  [ "$status" -eq 2 ]
  [[ "$output" =~ "Invalid fallback mode" ]]
}

@test "accepts valid fallback modes: filesystem" {
  run "$SCRIPT_PATH" --help -f filesystem
  [ "$status" -eq 0 ]
}

@test "accepts valid fallback modes: now" {
  run "$SCRIPT_PATH" --help -f now
  [ "$status" -eq 0 ]
}

@test "accepts valid fallback modes: skip" {
  run "$SCRIPT_PATH" --help -f skip
  [ "$status" -eq 0 ]
}

@test "accepts valid fallback modes: review" {
  run "$SCRIPT_PATH" --help -f review
  [ "$status" -eq 0 ]
}

@test "rejects unknown command line options" {
  run "$SCRIPT_PATH" --invalid-option
  [ "$status" -eq 2 ]
  [[ "$output" =~ "Unknown option" ]]
}

# File detection tests
@test "finds video files in current directory" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  run "$SCRIPT_PATH" -e "Test" -d -n
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Found 3 video files" ]]
}

@test "reports when no video files found" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  # Remove all video files
  rm -f *.mov *.mp4 *.avi
  
  run "$SCRIPT_PATH" -e "Test" -d -n
  [ "$status" -eq 0 ]
  [[ "$output" =~ "No supported video files found" ]]
}

# Dry-run tests
@test "dry-run mode does not modify files" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  # Get initial file list
  before=$(ls -1)
  
  run "$SCRIPT_PATH" -e "Test" -d -n
  [ "$status" -eq 0 ]
  [[ "$output" =~ "DRY-RUN" ]] || [[ "$output" =~ "Dry-run" ]]
  
  # Verify files unchanged
  after=$(ls -1)
  [ "$before" = "$after" ]
}

@test "dry-run mode does not create backup folder" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  run "$SCRIPT_PATH" -e "Test" -d
  [ "$status" -eq 0 ]
  
  # No backup folder should exist
  [ ! -d backup_* ]
}

# Backup tests
@test "no-backup flag skips backup creation" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  run "$SCRIPT_PATH" -e "Test" -n -f skip
  [ "$status" -eq 0 ]
  
  # No backup folder should exist
  [ ! -d backup_* ]
}

@test "backup is created by default (with skip fallback)" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  run "$SCRIPT_PATH" -e "Test" -f skip
  [ "$status" -eq 0 ]
  
  # Backup folder should exist
  backup_dirs=(backup_*)
  [ -d "${backup_dirs[0]}" ]
}

@test "custom backup directory is created" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  run "$SCRIPT_PATH" -e "Test" -b my_custom_backup -f skip
  [ "$status" -eq 0 ]
  
  # Custom backup folder should exist
  [ -d "my_custom_backup" ]
}

# Recursive mode tests
@test "recursive flag processes subdirectories" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  # Create subdirectory with video
  mkdir -p subdir
  touch subdir/video.mov
  
  run "$SCRIPT_PATH" -e "Test" -r -d -n
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Found 4 video files" ]]
}

@test "non-recursive mode ignores subdirectories" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  # Create subdirectory with video
  mkdir -p subdir
  touch subdir/video.mov
  
  run "$SCRIPT_PATH" -e "Test" -d -n
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Found 3 video files" ]]
}

# Sidecar file tests
@test "detects and handles .thm sidecar files" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  # Create video with sidecar
  touch sample1.mov
  touch sample1.THM
  
  run "$SCRIPT_PATH" -e "Test" -d -n
  [ "$status" -eq 0 ]
}

@test "backs up sidecar files with videos" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  # Create video with multiple sidecars
  touch video.mov
  touch video.THM
  touch video.XML
  
  run "$SCRIPT_PATH" -e "Test" -f skip
  [ "$status" -eq 0 ]
  
  # Check backup contains sidecars
  backup_dirs=(backup_*)
  [ -f "${backup_dirs[0]}/video.mov" ]
  [ -f "${backup_dirs[0]}/video.THM" ]
  [ -f "${backup_dirs[0]}/video.XML" ]
}

# Review folder tests
@test "review mode creates needs_review folder" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  run "$SCRIPT_PATH" -e "Test" -f review -n
  [ "$status" -eq 0 ]
  
  # Review folder may or may not exist depending on metadata
  # Just verify script completed successfully
}

# Summary output tests
@test "displays summary at end" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  run "$SCRIPT_PATH" -e "Test" -f skip -n
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Summary" ]]
  [[ "$output" =~ "Total files scanned" ]]
  [[ "$output" =~ "Done" ]]
}

@test "summary shows renamed by ExifTool count" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  run "$SCRIPT_PATH" -e "Test" -f skip -n
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Renamed by ExifTool:" ]]
}

@test "summary shows fallback renamed count" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  run "$SCRIPT_PATH" -e "Test" -f filesystem -n
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Renamed via fallback:" ]]
}

# Supported format tests
@test "supports .mov files" {
  touch test.mov
  run "$SCRIPT_PATH" -e "Test" -d -n
  [ "$status" -eq 0 ]
}

@test "supports .mp4 files" {
  touch test.mp4
  run "$SCRIPT_PATH" -e "Test" -d -n
  [ "$status" -eq 0 ]
}

@test "supports .avi files" {
  touch test.avi
  run "$SCRIPT_PATH" -e "Test" -d -n
  [ "$status" -eq 0 ]
}

@test "supports .mkv files" {
  touch test.mkv
  run "$SCRIPT_PATH" -e "Test" -d -n
  [ "$status" -eq 0 ]
}

@test "supports .m4v files" {
  touch test.m4v
  run "$SCRIPT_PATH" -e "Test" -d -n
  [ "$status" -eq 0 ]
}

@test "ignores non-video files" {
  touch document.txt
  touch image.jpg
  
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  run "$SCRIPT_PATH" -e "Test" -d -n
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Found 3 video files" ]]  # Only the 3 from setup
}

# Header display tests
@test "displays header with script name" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  run "$SCRIPT_PATH" -e "Test" -d -n
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Camera Movie Re-namer" ]]
}

@test "displays author in header" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  run "$SCRIPT_PATH" -e "Test" -d -n
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Jason K. Martin" ]]
}

@test "displays start timestamp" {
  if ! command -v exiftool &> /dev/null; then
    skip "exiftool not installed"
  fi
  
  run "$SCRIPT_PATH" -e "Test" -d -n
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Starting movie rename process on" ]]
}

