# Changelog

## 1.1.13

- Added the `Formatted` JSON pretty-print toggle and shared format controls to the Request body section in `RequestDetailPage`, matching the Response body section.
- Wrapped all individual inspector screens and routes in `Directionality(textDirection: TextDirection.ltr)` so they stay left-to-right even when pushed directly in an RTL host app.

## 1.1.12

- Forced `TextDirection.ltr` across the inspector overlay, in-app request banner, and speed test sheet so package UI always renders left-to-right regardless of the host app's RTL/LTR directionality.

## 1.1.11

- Improved media type parsing in `BodyCapture` and removed an unused import in `EndpointRequestsPage`.
- Updated `README.md` with a YouTube Shorts demo section, flat-square badges, a features overview, and a table of contents.

## 1.1.10

- Added a filterable request history screen for each slow endpoint, with search,
  method and status filters, error-only filtering, sorting, and detailed request
  list rows.
- Improved the slowest endpoints section to show endpoint paths separately
  from hosts and place average latency at the bottom right of each row.

## 1.1.9

- Added opt-in host-managed notification initialization and tap forwarding.
- Redacted URL credentials and sensitive query values in logs and inspector
  error details.
- Added user-only settings overrides and migrated schema v1 data. Since v1 did
  not record which settings users changed, customized v1 settings are discarded
  and must be selected again.
- Added an indexed request history for endpoint metrics and optional encrypted
  local history.
- Fixed inspector back handling so inner routes close before the overlay.

## 1.1.8

- Improved the settings Danger Zone with a prominent destructive action and confirmation dialog.
- Kept clear-all confirmation dialogs inside the inspector instead of presenting them over the host app.

## 1.1.7

- Fixed request JSON body detection so Tree and Pretty views work with any `Content-Type` header casing.
- Fixed text direction setup for latency chart labels.

## 1.1.6

- Removed unused connection quality UI from the speed test.
- Fixed speed test lint issues.

## 1.1.5

- Added side-by-side request comparison with vertically formatted JSON response bodies.

## 1.1.4

- Routed notification taps through the configured navigator key.
- Consumed malformed Chucker notification payloads to keep them out of app JSON handlers.

## 1.1.3

- Limited JSON body viewing to Tree and Pretty modes and clarified selected tab text.
- Improved multipart image attachment previews and retained upload data for media requests.
- Fixed Flutter Material localization lookup in the inspector overlay.
- Removed the request replay feature.

## 1.1.2

- Preserved host locales and localization delegates in the inspector overlay, including locale changes while open.
- Added safe Chucker notification payload parsing and tap routing, with app fallback handling for other payloads.

## 1.1.1

- Unified the package barrels on the shared logger API and made legacy adapter entry points re-export it.
- Serialized history writes, retained truncation flags, enforced UTF-8 byte limits, and added per-request and batch deletion.
- Streamed `package:http` responses to callers while retaining a bounded capture; recording no longer blocks Dio responses.
- Redacted sensitive URL query parameters, multipart fields, and form-encoded fields; replay rejects unresolved markers.
- Shared shell-safe cURL generation, preserved saved inspector settings and retention, and captured image dimensions.
- Updated video playback and capture documentation, including the limits for authenticated media URLs.

## 1.1.0

- Added a performance dashboard with latency distribution, request volume, status breakdown, success rate, response data totals, and call count ratio bars by method and host.
- Added request replay from the request detail screen with editable headers and body, plus a separate response view.
- Redacted headers are omitted from replay unless replaced. Truncated and multipart preview request bodies cannot be replayed.

## 1.0.12

- Added previews for multipart request file attachments.
- Migrated Material UI imports and sharing calls to their current APIs.

## 1.0.11

- Improved multipart request body capture and added support for file previews.

## 1.0.5

- Added Linux, macOS, and Windows desktop support and example runner setup.
- Added image previews and video response details to the media tab.
- Bounded retained media previews by the configured body size limit.

## 1.0.4

- Improved package analysis compatibility and documented the 1.0.3 release.

## 1.0.3

- Improved package metadata and compatibility across Flutter platforms.
- Added Chopper and `package:http` network logging adapters.

## 1.0.0

- Added the in-app HTTP inspector with bounded request history, banners, and optional system notifications.
- Added request capture for Dio and `package:http`.
- Added the shared `NetworkLogger` with Dio, Chopper, and HTTP adapters.
- Added configurable redaction, retention, filtering, export, and request detail tools.

## 0.1.0

- Added Dio and `package:http` adapters for capturing requests and responses.
- Added the in-app inspector, request filtering, body sizes, copy, cURL, and sharing.
- Added configurable in-app banners and system notification delivery.
- Added bounded local history, retention, and sensitive-header redaction.
- Added the shared `NetworkLogger` with Dio, Chopper, and HTTP adapters.
