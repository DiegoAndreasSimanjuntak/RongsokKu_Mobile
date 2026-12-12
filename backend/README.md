# RongsokKu MySQL API (Laragon)

Flutter uses this PHP REST API; it must not connect to MySQL directly.

## Local setup

1. Copy this `backend` folder into Laragon's document root as
   `C:\laragon\www\rongsokku_api`.
2. Start **Apache** and **MySQL** in Laragon.
3. Import `schema.sql` in phpMyAdmin or run it with the MySQL client. It creates
   the `rongsokku_mobile` database, sample material-price rows, and isolated
   demo accounts/data. The seed uses reserved demo emails and stable demo codes;
   re-importing it is idempotent and only normalizes the named phase fixtures.
   The script upgrades existing schemas idempotently; the API also checks and
   applies schema v2 when called against an older database.
4. Ensure the PHP `pdo_mysql` extension is enabled. `config.php` defaults to
   Laragon's usual local `root` account with an empty password; set
   `RONGSOKKU_DB_HOST`, `RONGSOKKU_DB_NAME`, `RONGSOKKU_DB_USER`, and
   `RONGSOKKU_DB_PASSWORD` in the PHP/Apache environment if your setup differs.
5. Check `http://localhost/rongsokku_api/api.php?resource=materials` in a
   browser. Flutter's Android-emulator default is
   `http://10.0.2.2/rongsokku_api/api.php`.

The app uses the `http` package for API requests and `image_picker` to select
photos (both declared in `pubspec.yaml`). Collector registration requires KTP
and shop photos; users can also upload a profile photo, warga can attach an
optional pickup photo, and collectors can update their shop photo. Top-up
requests require a transfer-proof photo.
The API base URL is read from `API_BASE_URL` in `DatabaseService`; no Firebase
or SQLite initialization is needed in `main.dart`.

For a physical Android device, use the computer's LAN address, for example:

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.20/rongsokku_api/api.php
```

The phone and computer must share a network, and Windows Firewall must allow
Apache traffic. For iOS Simulator, use the Mac's localhost URL. Use HTTPS and
proper authentication/authorization before exposing this development API to a
public network. The permissive CORS and Android cleartext settings in this
project are for local development only. iOS App Transport Security blocks
plain HTTP by default; use HTTPS for iOS, or configure a narrowly scoped
development exception in `ios/Runner/Info.plist` rather than enabling arbitrary
loads for a release build.

## Demo accounts

Import `schema.sql`, then use one of these accounts on the login screen. Tap a
demo row to fill and submit its credentials:

| Role | Email | Password |
| --- | --- | --- |
| Warga | `demo.warga@rongsokku.test` | `Demo12345!` |
| Pengepul | `demo.pengepul@rongsokku.test` | `Demo12345!` |
| Pengepul (Lapak Berkah) | `demo.pengepul2@rongsokku.test` | `Demo12345!` |
| Pengepul (Mandiri Adiarsa) | `demo.pengepul3@rongsokku.test` | `Demo12345!` |
| Pengepul (pending / menunggu verifikasi) | `demo.verifikasi@rongsokku.test` | `Demo12345!` |
| Admin | `demo.admin@rongsokku.test` | `Demo12345!` |

The seed creates three verified demo collectors with different categories,
distances, ratings, availability, and buying prices so warga can compare
listings. Sample activity is attached only to the demo warga and primary demo
collector: address, collector prices, open and assigned pickup requests, a
weighing example, a completed transaction, approved and pending top-ups, and
an open dispute. The two additional demo
collectors and newly registered collectors have their own collector IDs and no
top-ups or transactions, so their starting balance is zero. A separate pending
collector account populates the admin verification queue.

The demo accounts are for local coursework/testing only. To make a separate
administrator account, register it first and then grant it the admin role in
MySQL:

```sql
UPDATE users SET role = 'admin', status = 'active'
WHERE email = 'your-admin-email@example.com';
```

If `rongsokku_mobile` already exists, importing the updated `schema.sql` again
is safe: it adds missing demo rows, skips existing material names and demo
accounts, and normalizes the named pickup/dispute fixtures. It does not delete
existing users or unrelated transactions.

Register collector accounts through the app; they remain pending until an
admin verifies them. The verification screen displays the uploaded KTP and
shop photos; tap either photo to enlarge it. Admin access and owner access use
a 12-hour PHP session token. Private images are stored outside the web root in
`C:\laragon\rongsokku_private` by default, so KTP photos are not directly
publicly addressable. Set `RONGSOKKU_PRIVATE_STORAGE` to choose another
absolute storage path. Apache must be able to write to that directory.

Uploads accept JPG, PNG, or WebP images up to 5 MB. The API adds the required
image-path columns to an existing database automatically; importing the
database again is not needed. If uploads fail due to PHP limits, set
`upload_max_filesize` to at least `6M` and `post_max_size` to at least `7M` in
`php.ini`, then restart Apache in Laragon.

When a warga confirms a weighing result, the API completes the pickup request
and creates its `transactions` row with the final totals and commission in one
database transaction.
Collectors need an available deposit balance of at least Rp 50.000 to accept a
pickup request; the API checks this balance during the status change.

Pickup item JSON keeps `weight_kg` as the warga estimate. `actual_kg` stays null
until the collector records a weighing result; legacy weighed requests are read
with their old `weight_kg` value as the actual-weight fallback.

## Resources

All responses use `{"success": true, "data": ...}`. CRUD requests use JSON:

| Resource | Fields stored |
| --- | --- |
| `users` | `name`, `email`, `phone`, `role`, `status`, `password` (hashed server-side), profile image path |
| `addresses` | `user_id`, `label`, `detail`, `kelurahan`, `kecamatan`, `patokan`, `is_primary` |
| `materials` | `name`, `category`, `emoji`, `price_min`, `price_max`, `index_price` |
| `material_price_history` | material price snapshots and recording time |
| `collectors` | account/profile, opening hours, categories, rating, availability, private KTP/shop image paths |
| `collector_prices` | `collector_id`, `material_id`, `price` |
| `pickup_requests` | owner, optional collector, address snapshot, schedule/timestamps, status, item snapshot, estimate and optional private photo path |
| `transactions` | completed request, final weight/value, commission and detail snapshot |
| `topups` | collector, amount, sender, status, note and private proof image path |
| `disputes` | request, complaint, resolution, penalty and status |

Examples:

```text
GET    /api.php?resource=materials
GET    /api.php?resource=material_price_history&material_id=1&days=35
GET    /api.php?resource=stats
GET    /api.php?resource=collectors&action=metrics&id=1
POST   /api.php?resource=materials
PUT    /api.php?resource=materials&id=1
DELETE /api.php?resource=materials&id=1
POST   /api.php?resource=auth&action=login
```

Collector metrics are computed from pickup timestamps and outcomes. Punctuality
uses requests with `picked_at`; acceptance uses scheduled requests and
collector-cancelled requests; price compliance uses requests in `ditimbang` or
`selesai`. The current dispute decisions use free-text `resolution` values, so
`Pakai harga awal` is the explicit warga-favorable outcome; `Pakai hasil
timbang` and `Kompromi` are not counted as warga wins. A metric is `null` when
its denominator has no samples.

## Endpoint reference

Every route uses `api.php`; `resource` selects the endpoint. Except for login,
public reads, and warga registration, requests require
`Authorization: Bearer <session_token>`.

| Route | Methods / actions | Purpose and access |
| --- | --- | --- |
| `?resource=auth&action=login` | `POST` | Login for active or pending accounts; inactive accounts are rejected. |
| `?resource=auth&action=logout` | `POST` | Invalidates the bearer session; no role is required. |
| `?resource=auth&action=register_collector` | `POST` | Public collector registration; creates a pending account. |
| `?resource=users` | `GET`, `POST`, `PUT`, `DELETE` | Self/admin access per matrix; public `POST` always registers a warga. |
| `?resource=users&action=deactivate&id=...` | `POST` | Signed-in owner confirms with password; account becomes inactive. |
| `?resource=addresses` | `GET`, `POST`, `PUT`, `DELETE` | Owner/admin address management; a main address is protected while alternatives exist. |
| `?resource=materials` | `GET`, `POST`, `PUT`, `DELETE` | Public catalog reads; admin writes. Changed index prices are recorded. |
| `?resource=material_price_history&material_id=...&days=...` | `GET` | Public price history; writes are internal only. |
| `?resource=collectors` | `GET`, `PUT`, `DELETE` | Public verified listings; owner/admin profile and admin verification controls. Owner/admin may delete only without request or top-up history. |
| `?resource=collectors&action=metrics&id=...` | `GET` | Public verified-lapak metrics; owner/admin may view unverified-lapak metrics. |
| `?resource=collector_prices` | `GET`, `POST`, `PUT`, `DELETE` | Public reads; verified owner or admin writes. |
| `?resource=pickup_requests` | `GET`, `POST`, `PUT`, `DELETE` | Role-filtered request access; only warga create/edit, with deletes limited by status. |
| `?resource=pickup_requests&open=1` | `GET` | Verified collectors list unclaimed requests; optional `kecamatan` filter. |
| `?resource=pickup_requests&action=<action>&id=...` | `POST` | `accept`, `reject`, `cancel`, `pickup`, `weigh`, `confirm`, or `dispute` state actions. |
| `?resource=stats` | `GET` | Public aggregate totals from completed pickups. |
| `?resource=transactions` | `GET` | Related warga, collector, or admin reads; creation is internal to `confirm`. |
| `?resource=topups` | `GET`, `POST`, `PUT`, `DELETE` | Owner-collector/admin access; POST requires a transfer-proof image and rejection requires a note. |
| `?resource=disputes` | `GET`, `DELETE` | Related warga, collector, or admin reads; deletion is admin-only. |
| `?resource=disputes&action=resolve&id=...` | `POST` | Admin resolves a pending dispute. |
| `?resource=media&action=...&id=...` | `POST` | Authenticated image uploads for profile, collector verification/shop, pickup, and top-up proof. |
| `?resource=private_media&kind=...&id=...` | `GET` | Authenticated owner/admin access to private images. |

An admin resolves a dispute with
`POST /api.php?resource=disputes&action=resolve&id=...`. The JSON body contains
`resolution`, `penalty`, and optional `resolved_total` and `collector_note`.
When the related pickup is still `ditimbang`, an optional `resolved_total`
updates its total; the warga can then confirm it. Resolution and the request
total update are atomic.

Registration creates an account; log in with the resulting email and password.
Collector accounts are created with `pending` status. Pending collectors can
log in to review their status, but transaction, pricing, and top-up features
remain unavailable until an administrator approves them. Rejected or
deactivated accounts cannot log in. Only approved collectors appear in public
search.

## Resource access matrix

All writes require a valid bearer session token except public account
registration. Inactive accounts are denied even if an old token is presented.
An owner means the warga or collector linked to the requested row.

| Resource | GET | POST | PUT | DELETE |
| --- | --- | --- | --- | --- |
| `materials` | Public | Admin | Admin; validates price range and records changed index prices | Admin |
| `material_price_history` | Public; supports `material_id` and `days` | Internal only | Internal only | Internal only |
| `collectors` | Public verified profiles only; owner/admin see full profile | Admin | Owner profile fields; admin verification/administrative fields | Owner or admin only when no requests or top-ups reference the lapak |
| `collector_prices` | Public | Verified owner or admin | Verified owner (own rows) or admin | Verified owner (own rows) or admin |
| `users` | Admin all; other users self only | Public warga registration; role is forced to `warga` | Self profile or admin; role/status admin-only | Admin |
| `addresses` | Owner or admin | Authenticated owner; `user_id` is taken from session (admin may select owner) | Owner or admin | Owner or admin; a primary address can only be deleted if it is the user's only address |
| `pickup_requests` | Warga own; collector assigned; verified collectors may use `open=1`; admin all | Warga only; server prices and calculates totals | Warga owner edits while `menunggu`/`dijadwalkan`; status changes use actions | Warga owner only when completed/cancelled, or admin |
| `transactions` | Warga owner, related collector, or admin | Internal confirmation action only | Internal confirmation action only | Internal only |
| `topups` | Owning collector or admin | Owning verified collector; transfer-proof image required | Admin; rejection requires a note | Admin |
| `disputes` | Warga owner, related collector, or admin | Internal pickup `dispute` action only | Admin resolution only | Admin |
| `stats` | Public | Not allowed | Not allowed | Not allowed |
| `media`, `private_media` | Private media requires owner/admin token | Owner/admin upload | Not allowed | Not allowed |

Pickup status changes use
`POST /api.php?resource=pickup_requests&action=<action>&id=<id>` with the
actions `accept`, `reject`, `cancel`, `pickup`, `weigh`, `confirm`, and
`dispute`. The collector's acceptance requires a verified account and a
deposit balance of at least Rp 50.000. `confirm` creates the completed
transaction and increments the collector's transaction count atomically.
Direct writes to `transactions` and `disputes` are not supported.

Pickup request state machine:

```mermaid
stateDiagram-v2
    [*] --> menunggu
    menunggu --> dijadwalkan: accept (claim if open)
    menunggu --> dibatalkan: reject by assigned collector
    menunggu --> dibatalkan: cancel by warga
    dijadwalkan --> dijemput: pickup
    dijadwalkan --> dibatalkan: cancel by warga
    dijemput --> ditimbang: weigh
    ditimbang --> selesai: confirm by warga
    ditimbang --> ditimbang: dispute opened
    selesai --> [*]
    dibatalkan --> [*]
```

`dispute` creates a separate pending dispute and leaves the pickup in
`ditimbang`; after admin resolution, the warga still confirms completion through
`confirm`. `reject` requires a request assigned to that collector, while `cancel`
is only available to its warga owner.

## API smoke test

With the schema imported and the PHP API reachable, run:

```powershell
php backend\tests\api_smoke.php http://127.0.0.1:8000/api.php
```

The URL can also be supplied with `RONGSOKKU_API_URL`. The script logs into
the seeded demo roles, uses temporary uniquely named rows, tests permissions
and pickup transitions (including simultaneous claims), required top-up proof,
lapak deletion, session logout, and dispute resolution totals. It removes its
temporary database rows and uploaded image afterward. It requires PHP's `curl`
and `pdo_mysql` extensions.
