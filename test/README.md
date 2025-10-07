# Test Suite for Camera Movie Re-namer

This directory contains automated tests for `camera_movie_renamer.sh` using the [Bats](https://github.com/bats-core/bats-core) testing framework.

## Prerequisites

### Install Bats

**macOS:**
```bash
brew install bats-core
```

**Linux (Ubuntu/Debian):**
```bash
sudo apt-get install bats
```

**Manual Installation:**
```bash
git clone https://github.com/bats-core/bats-core.git
cd bats-core
sudo ./install.sh /usr/local
```

### Install ExifTool

The script requires ExifTool to be installed:

**macOS:**
```bash
brew install exiftool
```

**Linux:**
```bash
sudo apt install libimage-exiftool-perl
```

## Running Tests

### Run all tests:
```bash
bats test/camera_movie_renamer.bats
```

### Run specific test:
```bash
bats test/camera_movie_renamer.bats -f "displays help message"
```

### Verbose output:
```bash
bats test/camera_movie_renamer.bats --verbose-run
```

### TAP output (for CI/CD):
```bash
bats test/camera_movie_renamer.bats --formatter tap
```

## Test Coverage

The test suite covers:

- ✅ **Script existence and permissions**
- ✅ **Help and version display**
- ✅ **Command line flag validation**
- ✅ **File detection and format support**
- ✅ **Dry-run mode behavior**
- ✅ **Backup creation and custom directories**
- ✅ **Recursive vs non-recursive processing**
- ✅ **Sidecar file handling**
- ✅ **Review folder creation**
- ✅ **Fallback mode options**
- ✅ **Summary output format**
- ✅ **Header and author display**

## Test Structure

Each test:
1. **Setup**: Creates a temporary directory with sample video files
2. **Test**: Runs the script with specific flags/conditions
3. **Teardown**: Cleans up temporary files

Tests are isolated and can run in any order.

## CI/CD Integration

### GitHub Actions Example

Create `.github/workflows/test.yml`:

```yaml
name: Test

on: [push, pull_request]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3
      
      - name: Install dependencies
        run: |
          sudo apt-get update
          sudo apt-get install -y bats libimage-exiftool-perl
      
      - name: Run tests
        run: bats test/camera_movie_renamer.bats
```

## Adding New Tests

Follow the Bats syntax:

```bash
@test "description of what you're testing" {
  # Arrange - setup test conditions
  touch test_video.mov
  
  # Act - run the script
  run "$SCRIPT_PATH" -d -n
  
  # Assert - verify results
  [ "$status" -eq 0 ]
  [[ "$output" =~ "expected text" ]]
}
```

Common assertions:
- `[ "$status" -eq 0 ]` - Command succeeded
- `[ "$status" -ne 0 ]` - Command failed
- `[[ "$output" =~ "pattern" ]]` - Output contains pattern
- `[ -f "file" ]` - File exists
- `[ -d "dir" ]` - Directory exists
- `[ ! -e "path" ]` - Path does not exist

## Skipping Tests

Tests automatically skip if ExifTool is not installed:

```bash
if ! command -v exiftool &> /dev/null; then
  skip "exiftool not installed"
fi
```

## Troubleshooting

**Tests fail with "command not found":**
- Ensure `camera_movie_renamer.sh` is executable: `chmod +x camera_movie_renamer.sh`
- Run tests from project root directory

**Tests timeout:**
- Check if ExifTool is installed and in PATH
- Verify test files are being cleaned up properly

**Permission errors:**
- Ensure write access to `/tmp` directory (used for test files)

## Contributing

When adding new features to the script:
1. Write tests first (TDD approach)
2. Ensure all existing tests pass
3. Add tests for the new functionality
4. Run full test suite before committing

## License

MIT - Same as parent project

