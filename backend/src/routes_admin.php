<?php
declare(strict_types=1);

/**
 * API لوحة التحكم (/admin). كل المسارات دي للأدمن بس.
 * أول أدمن: php tools/make_admin.php "الاسم_المستعار"
 */

// جداول داخلية مالهاش لازمة في العرض (توكنات، captcha، rate limiting)
const DB_HIDDEN_TABLES = ['sessions', 'captchas', 'rate_limits', 'device_tokens'];

/**
 * أعمدة مبتظهرش أبداً في تبويب قاعدة البيانات:
 * - أسرار (باسوردات وتوكنات وأكواد)
 * - محتوى خاص بين شخصين أو لنفس الشخص (الرسايل الخاصة، الرسايل للمستقبل)
 */
function db_hidden_columns(string $table): array
{
    $always = ['password_hash', 'token_hash', 'token', 'answer_hash', 'consent_code'];
    $private = [
        'messages'       => ['body', 'media_path'],
        'future_letters' => ['body'],
        'weekly_entries' => ['photo_path'],
    ];
    return array_merge($always, $private[$table] ?? []);
}

function admin_user(): array
{
    $u = auth_user();
    require_role($u, 'admin');
    return $u;
}

return [

    ['GET', '#^/admin/stats$#', function () {
        admin_user();
        json_out(q(
            "select
               (select count(*) from users) as users,
               (select count(*) from users where last_seen > now() - interval '5 minutes') as online,
               (select count(*) from users where created_at > now() - interval '7 days') as new_week,
               (select count(*) from reports where status = 'open') as open_reports,
               (select count(*) from safety_flags where status = 'open') as open_flags,
               (select count(*) from safety_flags where status = 'open' and kind = 'self_harm') as open_self_harm,
               (select count(*) from bookings where status = 'awaiting_payment' and payment_ref <> '') as payments_to_check,
               (select count(*) from users where age_group = 'kids' and parent_consent = false) as kids_pending,
               (select count(*) from users where is_banned) as banned,
               (select count(*) from stories where status = 'pending')
                 + (select count(*) from weekly_entries where status = 'pending')
                 + (select count(*) from trusted_applications where status = 'pending')
                 + (select count(*) from plus_requests where status = 'pending') as pending_review"
        )->fetch());
    }],

    // ---------- قاعدة البيانات (عرض بس، مفيش تعديل) ----------
    ['GET', '#^/admin/db$#', function () {
        admin_user();
        $rows = q("select relname as name, n_live_tup as rows from pg_stat_user_tables
                   where schemaname = 'public' order by relname")->fetchAll();
        json_out(array_values(array_filter($rows, fn($r) => !in_array($r['name'], DB_HIDDEN_TABLES, true))));
    }],

    ['GET', '#^/admin/db/([a-z_][a-z0-9_]{0,62})$#', function ($p) {
        admin_user();
        $table = $p[1];
        if (in_array($table, DB_HIDDEN_TABLES, true)) fail(404, 'الجدول ده مش متاح');
        $cols = q("select column_name, data_type from information_schema.columns
                   where table_schema = 'public' and table_name = ? order by ordinal_position", [$table])->fetchAll();
        if (!$cols) fail(404, 'الجدول مش موجود');

        $names  = array_column($cols, 'column_name');
        $hidden = db_hidden_columns($table);
        $qi     = fn(string $c) => '"' . str_replace('"', '""', $c) . '"';   // الأسماء جاية من information_schema

        $select = implode(', ', array_map(fn($c) => in_array($c, $hidden, true) ? "null as {$qi($c)}" : $qi($c), $names));
        $where = '';
        $params = [];
        $search = trim((string)input('q', ''));
        if ($search !== '') {
            $searchable = array_values(array_diff($names, $hidden));
            $where = 'where ' . implode(' or ', array_map(fn($c) => "{$qi($c)}::text ilike ?", $searchable));
            $params = array_fill(0, count($searchable), '%' . mb_substr($search, 0, 100) . '%');
        }
        $order = in_array('id', $names, true) ? 'order by "id" desc'
               : (in_array('created_at', $names, true) ? 'order by "created_at" desc' : '');
        $per  = 50;
        $page = max(1, (int)input('page', 1));
        $total = (int)q("select count(*) from {$qi($table)} $where", $params)->fetchColumn();
        $rows = q("select $select from {$qi($table)} $where $order limit $per offset " . (($page - 1) * $per), $params)->fetchAll();

        json_out([
            'table'   => $table,
            'columns' => $cols,
            'hidden'  => $hidden,
            'rows'    => $rows,
            'total'   => $total,
            'page'    => $page,
            'pages'   => max(1, (int)ceil($total / $per)),
        ]);
    }],

    // ---------- البلاغات ----------
    ['GET', '#^/admin/reports$#', function () {
        admin_user();
        $status = input('status', 'open') === 'closed' ? 'closed' : 'open';
        json_out(q(
            "select r.*, ru.nickname as reporter_nickname,
                    tu.nickname as reported_nickname, tu.avatar as reported_avatar, tu.age_group as reported_age_group,
                    tu.is_banned as reported_banned,
                    (select count(distinct x.reporter_id) from reports x where x.reported_user_id = r.reported_user_id) as total_reports
             from reports r
             join users ru on ru.id = r.reporter_id
             join users tu on tu.id = r.reported_user_id
             where (r.status = 'open') = ?::boolean
             order by r.created_at desc limit 200",
            [$status === 'open' ? 'true' : 'false']
        )->fetchAll());
    }],

    ['POST', '#^/admin/reports/(\d+)$#', function ($p) {
        $a = admin_user();
        $r = q('select * from reports where id = ?', [$p[1]])->fetch();
        if (!$r) fail(404, 'البلاغ مش موجود');
        $action = (string)input('action', 'dismiss');
        if ($action === 'ban') {
            q("update users set is_banned = true where id = ? and role <> 'admin'", [$r['reported_user_id']]);
            q('delete from sessions where user_id = ?', [$r['reported_user_id']]);
            // كل البلاغات المفتوحة على نفس الشخص تتقفل
            q("update reports set status = 'banned', handled_by = ?, handled_at = now() where reported_user_id = ? and status = 'open'",
              [$a['id'], $r['reported_user_id']]);
        } elseif ($action === 'mute') {
            q("update users set muted_until = now() + interval '24 hours' where id = ? and role = 'user'", [$r['reported_user_id']]);
            q("update reports set status = 'muted', handled_by = ?, handled_at = now() where id = ?", [$a['id'], $r['id']]);
        } else {
            q("update reports set status = 'dismissed', handled_by = ?, handled_at = now() where id = ?", [$a['id'], $r['id']]);
        }
        json_out(['ok' => true]);
    }],

    // ---------- تنبيهات الأمان (إيذاء النفس / التنمر) ----------
    ['GET', '#^/admin/flags$#', function () {
        admin_user();
        json_out(q(
            "select f.*, u.nickname, u.avatar, u.age_group
             from safety_flags f join users u on u.id = f.user_id
             where f.status = ?
             order by (f.kind = 'self_harm') desc, f.created_at desc limit 200",
            [input('status', 'open') === 'handled' ? 'handled' : 'open']
        )->fetchAll());
    }],

    ['POST', '#^/admin/flags/(\d+)/handle$#', function ($p) {
        admin_user();
        q("update safety_flags set status = 'handled' where id = ?", [$p[1]]);
        json_out(['ok' => true]);
    }],

    // ---------- المستخدمين ----------
    ['GET', '#^/admin/users$#', function () {
        admin_user();
        $qstr = trim((string)input('q', ''));
        json_out(q(
            "select u.id, u.nickname, u.avatar, u.age_group, u.role, u.is_banned, u.muted_until, u.parent_consent,
                    u.created_at, u.last_seen,
                    (select count(*) from reports r where r.reported_user_id = u.id) as reports_count,
                    (select count(*) from thanks t where t.to_user = u.id) as thanks_count
             from users u
             where ? = '' or u.nickname ilike ?
             order by u.last_seen desc limit 100",
            [$qstr, '%' . $qstr . '%']
        )->fetchAll());
    }],

    ['POST', '#^/admin/users/(\d+)/ban$#', function ($p) {
        $a = admin_user();
        if ((int)$p[1] === (int)$a['id']) fail(422, 'مينفعش تحظر نفسك');
        q("update users set is_banned = true where id = ? and role <> 'admin'", [$p[1]]);
        q('delete from sessions where user_id = ?', [$p[1]]);
        json_out(['ok' => true]);
    }],

    ['POST', '#^/admin/users/(\d+)/unban$#', function ($p) {
        admin_user();
        q('update users set is_banned = false, muted_until = null where id = ?', [$p[1]]);
        q("update reports set status = 'dismissed' where reported_user_id = ? and status = 'open'", [$p[1]]);
        json_out(['ok' => true]);
    }],

    ['POST', '#^/admin/users/(\d+)/role$#', function ($p) {
        $a = admin_user();
        $role = (string)input('role', 'user');
        if (!in_array($role, ['user', 'moderator', 'admin'], true)) fail(422, 'دور غلط (الدكاترة من تبويب الدكاترة)');
        if ((int)$p[1] === (int)$a['id']) fail(422, 'مينفعش تغير دورك بنفسك');
        $t = q('select age_group from users where id = ?', [$p[1]])->fetch();
        if (!$t) fail(404, 'المستخدم مش موجود');
        if ($role !== 'user' && $t['age_group'] !== 'adults') fail(422, 'المشرفين لازم يكونوا كبار (18+)');
        q('update users set role = ? where id = ?', [$role, $p[1]]);
        q('delete from doctor_profiles where user_id = ?', [$p[1]]);
        json_out(['ok' => true]);
    }],

    // ---------- الدكاترة ----------
    ['GET', '#^/admin/doctors$#', function () {
        admin_user();
        json_out(q(
            "select d.*, u.nickname, u.last_seen,
                    (select count(*) from bookings b where b.doctor_id = d.user_id and b.status in ('confirmed','done')) as sessions
             from doctor_profiles d join users u on u.id = d.user_id order by d.full_name"
        )->fetchAll());
    }],

    ['POST', '#^/admin/doctors$#', function () {
        admin_user();
        $nick = trim((string)input('nickname', ''));
        $name = trim((string)input('full_name', ''));
        $spec = trim((string)input('specialty', ''));
        if ($nick === '' || $name === '' || $spec === '') fail(422, 'اكتب الاسم المستعار والاسم والتخصص');
        $u = q('select * from users where lower(nickname) = lower(?)', [$nick])->fetch();
        if (!$u) fail(404, 'مفيش مستخدم بالاسم ده. الدكتور لازم يعمل حساب من التطبيق الأول');
        if ($u['age_group'] !== 'adults') fail(422, 'الدكتور لازم يكون حساب كبار');
        q("update users set role = 'doctor' where id = ?", [$u['id']]);
        q('insert into doctor_profiles (user_id, full_name, specialty, bio, session_price, session_minutes)
           values (?, ?, ?, ?, ?, ?)
           on conflict (user_id) do update set full_name = excluded.full_name, specialty = excluded.specialty,
             bio = excluded.bio, session_price = excluded.session_price, session_minutes = excluded.session_minutes',
          [$u['id'], mb_substr($name, 0, 80), mb_substr($spec, 0, 80), mb_substr((string)input('bio', ''), 0, 600),
           max(0, (int)input('session_price', 0)), max(15, min(120, (int)input('session_minutes', 45)))]);
        json_out(['ok' => true], 201);
    }],

    ['PUT', '#^/admin/doctors/(\d+)$#', function ($p) {
        admin_user();
        $d = q('select * from doctor_profiles where user_id = ?', [$p[1]])->fetch();
        if (!$d) fail(404, 'الدكتور مش موجود');
        q('update doctor_profiles set full_name = ?, specialty = ?, bio = ?, session_price = ?, session_minutes = ?, available = ?
           where user_id = ?', [
            mb_substr((string)input('full_name', $d['full_name']), 0, 80),
            mb_substr((string)input('specialty', $d['specialty']), 0, 80),
            mb_substr((string)input('bio', $d['bio']), 0, 600),
            max(0, (int)input('session_price', $d['session_price'])),
            max(15, min(120, (int)input('session_minutes', $d['session_minutes']))),
            input('available', db_bool($d['available'])) ? 'true' : 'false',
            $p[1],
        ]);
        json_out(['ok' => true]);
    }],

    ['DELETE', '#^/admin/doctors/(\d+)$#', function ($p) {
        admin_user();
        q('delete from doctor_profiles where user_id = ?', [$p[1]]);
        q("update users set role = 'user' where id = ? and role = 'doctor'", [$p[1]]);
        json_out(['ok' => true]);
    }],

    // ---------- الحجوزات والدفع ----------
    ['GET', '#^/admin/bookings$#', function () {
        admin_user();
        json_out(q(
            "select b.*, s.starts_at, d.full_name as doctor_name, u.nickname as patient_nickname
             from bookings b join doctor_slots s on s.id = b.slot_id
             join doctor_profiles d on d.user_id = b.doctor_id
             join users u on u.id = b.user_id
             where s.starts_at > now() - interval '30 days'
             order by (b.status = 'awaiting_payment' and b.payment_ref <> '') desc, s.starts_at desc limit 200"
        )->fetchAll());
    }],

    ['POST', '#^/admin/bookings/(\d+)/(confirm|cancel|done)$#', function ($p) {
        admin_user();
        $status = ['confirm' => 'confirmed', 'cancel' => 'cancelled', 'done' => 'done'][$p[2]];
        $b = q('select * from bookings where id = ?', [$p[1]])->fetch();
        if (!$b) fail(404, 'الحجز مش موجود');
        q('update bookings set status = ? where id = ?', [$status, $b['id']]);
        if ($status === 'confirmed') {
            push_to_user((int)$b['user_id'], '✅ الحجز اتأكد', 'جلستك مع الدكتور اتأكدت، هنفكرك قبلها', ['type' => 'booking']);
            push_to_user((int)$b['doctor_id'], '📅 جلسة متأكدة', 'في جلسة جديدة اتأكد دفعها', ['type' => 'booking']);
        } elseif ($status === 'cancelled') {
            push_to_user((int)$b['user_id'], '📅 الحجز اتلغى', 'كلمنا لو محتاج مساعدة في الحجز', ['type' => 'booking']);
        }
        json_out(['ok' => true]);
    }],
];
