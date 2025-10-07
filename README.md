# Camera Movie Re-namer

A fast, safe movie file renamer powered by ExifTool. It renames common video formats using CreateDate (or robust fallbacks) to `YYYY-MM-DD_HHMMSS[_Category-Event][-counter].ext` format. Automatically handles camera-generated sidecar files and optionally creates backups with live progress display.

## Features

* **Multi-format support**: MP4, M4V, MOV, AVI, MTS, MXF, MPG, MPEG, WMV, MKV, 3GP, 3G2, WEBM
* **Smart renaming**: `YYYY-MM-DD_HHMMSS.ext` or `YYYY-MM-DD_HHMMSS_Category-Event.ext` using `CreateDate`
* **Optional Category & Event**: Add organization metadata when you know the event, or skip for simple timestamp renaming
* **Sidecar-aware**: Automatically renames camera-generated sidecars (.thm, .lrf, .xml, .xmp, .sidecar, .bim, .modd)
* **Robust fallbacks**: When CreateDate missing - use filesystem mtime, current time, skip, or move to review folder
* **Backups**: Optional full backup with directory structure preserved
* **Interactive backup progress**: Live percentage shown while copying files (interactive mode)
* **Recursive mode**: Optionally process subdirectories
* **Interactive mode**: User-friendly prompts with sensible defaults
* **Command line mode**: Scriptable with flags for automation
* **Dry-run**: Preview changes before committing

## Requirements

* **ExifTool** in your `PATH` (`exiftool -ver` should work)
* Bash shell (macOS/Linux by default; on Windows use WSL or Git Bash)

## Installation

No install needed. Clone/download this repository.

```bash
chmod +x camera_movie_renamer.sh
```

## Usage

### Interactive Mode (Default)

Run the script in the directory containing your videos (or at a parent directory if using recursive mode).

```bash
./camera_movie_renamer.sh
```

You will be prompted for:

* **Recursive processing**: Include subdirectories (default: No)
* **Backup creation**: Create a timestamped backup folder (default: Yes). In interactive mode, a live progress percentage is shown during the backup copy.
* **Custom backup directory**: Optional custom folder name (default: auto timestamp)
* **Fallback mode**: When CreateDate missing (default: filesystem)
  * `filesystem` - Use file modification time
  * `now` - Use current time
  * `skip` - Leave file unchanged
  * `review` - Move to review folder for manual handling
* **Add category/event**: Choose whether to add organizational metadata (default: Yes)
  * If Yes: **Category** - Optional prefix like `Fam`, `Street`, `Art` (default: Fam)
  * If Yes: **Event** - Short descriptor (1–3 words, no spaces, max 12 chars)
  * If No: Uses simple `YYYY-MM-DD_HHMMSS.ext` format
* **Subseconds**: Include milliseconds in filename (default: No)
* **Dry-run**: Preview only, no changes (default: No)

### Command Line Mode

For automation or batch processing, you can specify options directly:

```bash
./camera_movie_renamer.sh [OPTIONS]
```

**Options:**

* `-e, --event EVENT` - Event descriptor (1-3 words, no spaces, max 12 chars) [optional]
* `-c, --category CATEGORY` - Category prefix (e.g., Fam, Street, Art) [default: Fam]
* `-r, --recursive` - Process subdirectories recursively
* `-n, --no-backup` - Do not create backup copies
* `-b, --backup-dir DIR` - Custom backup directory (default: auto timestamp)
* `-f, --fallback MODE` - When CreateDate missing: `filesystem | now | skip | review` (default: filesystem)
* `-S, --no-subsec` - Do not include subseconds in output filename (default: off)
* `-d, --dry-run` - Show what would happen without changing files
* `-i, --interactive` - Force interactive mode (default when no options given)
* `-h, --help` - Show help message

**Note:** Any command line option disables interactive mode unless `-i` is specified. Event is optional - if omitted, files are renamed with simple timestamp format.

**Examples:**

```bash
# Basic usage - interactive mode
./camera_movie_renamer.sh

# With event and category
./camera_movie_renamer.sh -e "Vacation2024"
./camera_movie_renamer.sh -e "Wedding" -c "Art"

# Recursive processing with custom category
./camera_movie_renamer.sh -e "Birthday" -c "Fam" -r

# Skip backup creation
./camera_movie_renamer.sh --event "Street" --no-backup --recursive

# Move files without metadata to review folder
./camera_movie_renamer.sh -e "Party" -f review

# Use current time for files missing metadata
./camera_movie_renamer.sh --fallback now

# Dry-run to preview changes
./camera_movie_renamer.sh -d -r

# Custom backup directory
./camera_movie_renamer.sh -b my_backup_2025

# Simple timestamp format (no event) - great for sorting large folders later
./camera_movie_renamer.sh -r -n

# Show help
./camera_movie_renamer.sh --help
```

Resulting filenames:

**With category and event:**
```
2025-10-06_143052_Fam-Birthday.mov
2025-10-06_143052_Fam-Birthday-1.mov    (duplicate timestamp gets counter)
2025-10-06_143053_Fam-Birthday.mp4
2025-10-06_143054_Street-Event.avi
```

**Simple timestamp format (no event):**
```
2025-10-06_143052.mov
2025-10-06_143053.mp4
2025-10-06_143054.avi
2025-10-06_143054-1.avi    (duplicate timestamp gets counter)
```

**With subseconds:**
```
2025-10-06_143052.123_Fam-Birthday.mov    (with event)
2025-10-06_143053.456.mp4                 (without event)
```

## Supported Formats

**Video:**
* `MP4, M4V, MOV, AVI, MTS, MXF, MPG, MPEG, WMV, MKV, 3GP, 3G2, WEBM`

**Camera-Generated Sidecars (auto-renamed):**
* `.thm` - Thumbnail images (Canon, Panasonic, etc.)
* `.lrf` - Low-resolution proxy (Sony)
* `.xml` - Metadata (Canon, Panasonic, Sony)
* `.xmp` - Adobe XMP metadata
* `.sidecar` - Blackmagic RAW metadata
* `.bim` - Clip metadata
* `.modd` - Metadata (JVC)

## Fallback Modes

When a video file is missing `CreateDate` metadata:

1. **filesystem** (default): Uses file modification time from filesystem
2. **now**: Uses current timestamp
3. **skip**: Leaves file unchanged with original name
4. **review**: Moves file (and sidecars) to `needs_review_YYYYMMDD_HHMMSS/` folder for manual review

The review mode is particularly useful for identifying problematic files that need metadata correction.

## Windows Tips

* Use **WSL** (Ubuntu) or **Git Bash** to run the script.
* Install ExifTool:
  * WSL: `sudo apt install libimage-exiftool-perl`
  * Or download from [exiftool.org](https://exiftool.org/)
* Ensure `exiftool` is in `PATH`

## Safety and Logging

* Backups are optional but recommended. When enabled, the script copies all video files and sidecars to a folder like `backup_YYYYMMDD_HHMMSS/`, preserving subdirectory structure.
* In interactive mode, backup progress shows live percentage by total bytes.
* All output goes to stdout/stderr. To log to a file, redirect the output:

```bash
# Log everything to a file
./camera_movie_renamer.sh -r > rename.log 2>&1

# Log only errors to a file
./camera_movie_renamer.sh -r 2> errors.log
```

## Recommended Workflow

1. **Review your videos**: Check which files are in the target directory
2. **Run in dry-run mode first**: `./camera_movie_renamer.sh -d` to preview changes
3. **Create backups**: Use default backup (enabled by default) for safety
4. **Process files**: Run normally to rename
5. **Review folder**: If using `-f review`, check `needs_review_*/` for files without metadata
6. **Verify results**: Check renamed files and summary output

## Sidecar Handling

The script automatically handles camera-generated sidecar files:

**Example:**
```
Before:
  MVI_1234.MOV
  MVI_1234.THM
  MVI_1234.XML

After:
  2025-10-06_143052_Fam-Party.mov
  2025-10-06_143052_Fam-Party.THM
  2025-10-06_143052_Fam-Party.XML
```

**Backup:** All sidecars are backed up with their video files

**Renaming:** Sidecars follow their video file's new name automatically

**Review mode:** Sidecars move to review folder with their video

## Summary Output

After processing, the script displays a summary:

**Example 1: Using fallback mode `filesystem` or `now`**
```
==== Summary ====
Total files scanned: 25
Renamed by ExifTool: 20
Renamed via fallback: 5
Done.
```

**Example 2: Using fallback mode `review`**
```
==== Summary ====
Total files scanned: 25
Renamed by ExifTool: 22
Renamed via fallback: 0
Moved to review folder (no metadata): 3
Done.
```

**Example 3: Using fallback mode `skip`**
```
==== Summary ====
Total files scanned: 25
Renamed by ExifTool: 20
Renamed via fallback: 0
Skipped (no metadata): 5
Done.
```

* **Renamed by ExifTool**: Files with valid CreateDate metadata
* **Renamed via fallback**: Files using fallback mode (filesystem/now) - only shown for those modes
* **Moved to review**: Files moved to review folder - only shown when using review mode
* **Skipped**: Files left unchanged - only shown when using skip mode

## Limitations

* Files missing `CreateDate` rely on fallback behavior
* Subseconds may not be available for all video formats
* Collision handling uses `-1`, `-2` suffixes for duplicate timestamps

## Testing

The project includes a comprehensive test suite using [Bats (Bash Automated Testing System)](https://github.com/bats-core/bats-core).

### Install Bats

**macOS:**
```bash
brew install bats-core
```

**Linux:**
```bash
sudo apt-get install bats
```

### Run Tests

```bash
# Run all tests
bats test/camera_movie_renamer.bats

# Run with verbose output
bats test/camera_movie_renamer.bats --verbose-run

# Run specific test
bats test/camera_movie_renamer.bats -f "displays help message"
```

See [test/README.md](test/README.md) for detailed testing documentation.

## Contributing

Issues and pull requests are welcome. Please keep changes focused and include a brief description of the use case.

**Before submitting:**
1. Run the test suite: `bats test/camera_movie_renamer.bats`
2. Add tests for new features
3. Ensure all tests pass

## License

MIT — see [LICENSE](LICENSE) for details.

## Author

**Jason K. Martin**

## Related Projects

* [Camera Photo Re-namer](https://github.com/Jmartgraphix/camera_photo_renamer) - Similar tool for photo files (RAW/JPEG/HEIF/PNG/TIFF)

