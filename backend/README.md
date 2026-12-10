# RongsokKu MySQL API (Laragon)

Flutter uses this PHP REST API; it must not connect to MySQL directly.

## Local setup

1. Copy this `backend` folder into Laragon's document root as
   `C:\laragon\www\rongsokku_api`.
2. Start **Apache** and **MySQL** in Laragon.
3. Import `schema.sql` in phpMyAdmin or run it with the MySQL client. It creates
   the `rongsokku_mobile` database, sample material-price rows, and isolated
   demo accounts/data. The seed uses reserved demo emails and stable demo codes;
   importing it again does not duplicate those rows or reset demo activity.
4. Ensure the PHP `pdo_mysql` extension is enabled. `config.php` defaults to
   Laragon's usual local `root` account with an empty password; set
   `RONGSOKKU_DB_HOST`, `RONGSOKKU_DB_NAME`, `RONGSOKKU_DB_USER`, and
   `RONGSOKKU_DB_PASSWORD` in the PHP/Apache environment if your setup differs.
5. Check `http://localhost/rongsokku_api/api.php?resource=materials` in a
   browser. Flutter's Android-emulator default is
   `http://10.0.2.2/rongsokku_api/api.php`.

The app only needs the `http` package (already declared in `pubspec.yaml`).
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
| Admin | `demo.admin@rongsokku.test` | `Demo12345!` |

The seed creates three verified demo collectors with different categories,
distances, ratings, availability, and buying prices so warga can compare
listings. Sample activity is attached only to the demo warga and primary demo
collector: address, collector prices, pickup requests, a completed transaction,
approved and pending top-ups, and an open dispute. The two additional demo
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
is safe for these seeds: it adds missing demo rows and skips existing material
names, demo emails, request codes, top-up codes, and dispute codes. It does not
delete existing users or transactions.

Register collector accounts through the app; they remain pending until an
admin verifies them. Local top-up requests save their amount and sender, but
the current app does not upload transfer-proof images, so verify transfers
outside the app before approving them.

When a warga confirms a weighing result, the app updates the pickup request and
creates a corresponding `transactions` row with the final totals and commission.

## Resources

All responses use `{"success": true, "data": ...}`. CRUD requests use JSON:

| Resource | Fields stored |
| --- | --- |
| `users` | `name`, `email`, `phone`, `role`, `status`, `password` (hashed server-side) |
| `addresses` | `user_id`, `label`, `detail`, `kelurahan`, `kecamatan`, `patokan`, `is_primary` |
| `materials` | `name`, `category`, `emoji`, `price_min`, `price_max`, `index_price` |
| `collectors` | account/profile, opening hours, categories, rating and availability |
| `collector_prices` | `collector_id`, `material_id`, `price` |
| `pickup_requests` | owner, collector, address snapshot, schedule, status, item snapshot and estimate |
| `transactions` | completed request, final weight/value, commission and detail snapshot |
| `topups` | collector, amount, sender, status, note and proof image path |
| `disputes` | request, complaint, resolution, penalty and status |

Examples:

```text
GET    /api.php?resource=materials
POST   /api.php?resource=materials
PUT    /api.php?resource=materials&id=1
DELETE /api.php?resource=materials&id=1
POST   /api.php?resource=auth&action=login
```

For an admin decision on a dispute whose pickup request is still `ditimbang`,
the `PUT disputes&id=...` body may include `resolved_total` with the amount
selected by the admin and `resolve_dispute: true`. The API updates that
request total and closes the dispute atomically. Resolved requests are not
financially rewritten; the decision is recorded without changing completed
transaction, commission, or collector balance history.

Registration creates an account; log in with the resulting email and password.
Collector accounts are created with `pending` status and must be approved by an
administrator before they can log in and appear in public search.
