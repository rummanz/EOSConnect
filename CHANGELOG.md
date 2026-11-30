# Changelog

All notable changes to EOSConnect are documented here.

## [1.0] - 2026-12-01

First public release of the revived EOSConnect. This release consolidates
the original elementary OS application with the 2026 backend and feature
work needed for KDE Connect protocol v8.

### Added

- Device discovery, pairing, connection management, and automatic
  reconnection for KDE Connect-compatible devices.
- Native GTK application with a device list, per-device settings, and
  global settings.
- Plugin support with per-device activation and configuration:
  - Ping
  - Battery reporting and low-battery notifications
  - Notification forwarding
  - File sharing (send and receive)
  - Run commands
  - Clipboard synchronization
  - Multimedia / MPRIS control
  - System volume control
  - Telephony, calls, and SMS
  - Find My Phone
  - Remote input
- File sharing from the application, the Wingpanel indicator, the dock
  quicklist, and the Files context menu through Contractor.
- Multi-file sending with a native file picker.
- Dock progress reporting for incoming and outgoing file transfers using
  the Unity LauncherEntry API.
- A single aggregated completion notification per file-transfer batch,
  with a success tick or an error icon.
- SMS composition, SMS history by contact, and incoming SMS
  notifications.
- SMS storage through SQLite, with an in-memory fallback store.
- Contact loading from Evolution Data Server address books, including
  contact photos and multiple phone-number fields.
- Phone-number normalization and contact deduplication.
- Notification forwarding with per-application send filters.
- Remote command allowlisting with a GTK add/edit/remove editor and
  command-list synchronization with paired devices.
- Clipboard synchronization for plaintext content.
- MPRIS player discovery, playback controls, metadata, album art,
  volume, seeking, looping, and shuffle support.
- PipeWire/PulseAudio sink discovery, volume, mute, and default-sink
  control.
- Incoming-call, missed-call, talking, and call-cancellation handling.
- Automatic pause and resume of playing MPRIS media during calls.
- Mute-call notification action.
- Find My Phone packet handler and application/indicator actions.
- Native Wingpanel indicator with a D-Bus control interface.
- Wingpanel device selection, with automatic selection of the first
  connected paired device.
- Wingpanel actions for sending files, sending SMS, finding the phone,
  opening SMS history, and unpairing.
- Remote mouse and keyboard input on X11 through AT-SPI.
- Experimental remote input through the
  `org.freedesktop.portal.RemoteDesktop` portal for Wayland.
- AppStream metadata with release information.
- French and Ukrainian translations.
- Reproducible Debian packaging through `packaging/build-deb.sh`.
- A Debian package with computed runtime dependencies, stripped
  binaries, GSettings schema hooks, and an optional Wingpanel module.

### Changed

- Updated the embedded mconnect-derived backend for KDE Connect protocol
  v8, including the connection handshake, identity capability exchange,
  pairing flow, and file-transfer port range.
- Reworked the device connection lifecycle with a connection timeout and
  guards against late asynchronous callbacks.
- The application device list now hides devices that are not reachable
  and removes their settings pages when they disconnect.
- The Wingpanel indicator now shows only paired, connected devices and
  only one device at a time.
- Unpaired devices are no longer shown as connected in the Wingpanel
  indicator.
- File-transfer progress is shown in the dock instead of a progress
  window or repeated progress notifications.
- The quicklist and Contractor entries are limited to available devices.
- Replaced fatal closed-channel sends with guarded warnings.
- Replaced several fatal notification and assertion paths with safe
  handling.
- Improved the Vala API compatibility of the revived codebase.
- The README now documents verified features, packaging, remote-input
  limitations, and project direction.

### Fixed

- KDE Connect pairing and connection handshake failures.
- File transfers between the desktop and Android devices.
- Plugin settings windows not opening or updating correctly.
- Contractor file cleanup on startup and shutdown.
- A crash caused by modifying the dock quicklist while iterating it.
- Device unpairing now sends the unpair packet, stops communication, and
  no longer crashes the application.
- The "Forget selected device" button now performs a real unpair.
- The obsolete refresh button was removed from the device list.
- Contact list display on startup.
- SMS tab navigation from the quicklist.
- Sending SMS to a bare phone number without a saved contact.
- Unpaired devices appearing in the dock quicklist.
- SQLite query escaping and handling of a missing or unopened database.
- Contact matching between SMS contacts and address-book contacts.
- Address-book loading failures no longer abort the application.
- Null output-stream sends no longer crash the application.
- Notification text handling no longer crashes on malformed content.
- GVariant construction for the remote-input portal.

### Known limitations

- Wayland remote input is experimental and currently unavailable on
  elementary OS because its portal backend does not implement
  `RemoteDesktop`.
- Closing a forwarded notification on one device does not close it on the
  other device.
- Remote commands do not yet have a confirmation UI.
- Remote phone-file browsing is not implemented.
- SMS composition, SMS history, and address-book contacts are implemented
  but still need end-to-end testing with a paired phone.
- The welcome/setup screen, public device-name setting, and further
  translation and code-cleanup work remain planned.
- The generated package is architecture-specific; the current release is
  built for `amd64`.

### Packaging

- Package: `eos-connect_1.0_amd64.deb`
- Build: `./packaging/build-deb.sh`
- Install: `sudo apt install ./dist/eos-connect_1.0_amd64.deb`
