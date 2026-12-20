# KioskKhata Releases

Each CI build creates a versioned subfolder following the format:

```text
releases/
└── releasevX.xxx.xx/
    ├── kioskkhata-android-debug-releasevX.xxx.xx.apk
    ├── kioskkhata-web-releasevX.xxx.xx.zip
    └── RELEASE_INFO.txt
```

## Versioning Format
`releasev<MAJOR>.<MINOR-3-digit>.<BUILD-2-digit>`
- `MAJOR` and `MINOR` come from `pubspec.yaml` (`version: X.Y.Z+B`).
- `BUILD` is the zero-padded GitHub Actions `run_number` so every CI build receives a unique version folder automatically.

## Note on Git Storage
- Compiled `.apk` binaries are large (~70–100+ MB) and are excluded from git history via `.gitignore`.
- Every CI run automatically uploads both versioned artifacts to **GitHub Actions Artifacts** and publishes a permanent **GitHub Release** tagged `releasevX.xxx.xx` with the matching `.apk`, `.zip`, and `RELEASE_INFO.txt`.
