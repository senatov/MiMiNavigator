# Photo EXIF metadata and batch image conversion on macOS

MiMiNavigator can show a photo’s EXIF capture date and GPS location, restore its filesystem dates, and carry its metadata into a converted image. These workflows were introduced in v0.9.2.5 on Apple silicon with macOS 27 or later.

## View EXIF dates and GPS locations

Open a local or mounted cloud folder, such as OneDrive, and switch the panel to **Thumbnail view**. An embedded photo date appears as metadata becomes available. A globe opens the recorded GPS location. In **Settings → Panels → Thumbnail map**, choose Apple Maps, Google Maps, Google Earth (Web), or OpenStreetMap.

## Set file dates from EXIF and add Finder Comments

1. In **Thumbnail view**, select the photos you want to update.
2. Right-click a selected photo and choose **Apply Photo Metadata**.
3. Check the result notification or file operation history for the outcome of each named photo.

Use **Undo** in the notification or file operation history to restore the previous file dates and Finder comments during the current app session. For a batch, Undo restores each eligible change and lists any files it skipped because the file or metadata changed after the update.

The command sets both **Created** and **Modified** to the original EXIF capture date, or to the digitized EXIF date when the original is missing. It uses the embedded time offset when present and the Mac’s current time zone otherwise. Photos without GPS can still have both dates restored. Photos without a readable EXIF date keep their filesystem dates.

With GPS, the app requests English place names from Apple Maps and appends a short line such as `Italy, Pinerolo · 15.10.2026` to **Finder → Get Info → Comments**. It preserves existing text and skips identical lines. If the location lookup or Finder automation fails, the file date changes still apply.

## Convert HEIC to PNG, JPEG, or another supported format with metadata

For one file, right-click and open **Media Info & Convert**. Choose a format and leave **Keep image metadata** enabled. **Same as Source** uses the source folder by default. **Choose Folder…** saves an explicit destination for future conversions. After **Convert**, keyboard focus returns to the file panel and selection advances in the current list order.

For a batch, select at least two files with the same extension, right-click a selected file, and choose a format from **Convert Selected Media…**. Batch conversion always enables metadata preservation, saves results beside their sources, and keeps the originals. The target format controls which embedded metadata fields it can store. The batch menu offers formats supported by the metadata-preserving workflow.

When image-to-image conversion keeps metadata and can read a capture date, both the creation and modification dates of the new file are set to that capture time.
