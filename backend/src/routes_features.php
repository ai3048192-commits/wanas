<?php
declare(strict_types=1);

/**
 * المميزات الجديدة: إشعارات، تحديات يومية، "شكراً إنك سمعتني"، رسايل صوتية،
 * حجز جلسات مع الدكاترة، أدوات المشرفين، وموافقة ولي الأمر.
 */

return [

    // ================= Push devices =================
    ['POST', '#^/devices$#', function () {
        $u = auth_user();
        $token = trim((string)input('token', ''));
        if ($token === '' || strlen($token) > 4096) fail(422, 'توكن غلط');
        q('insert into device_tokens (token, user_id, platform, updated_at) values (?, ?, ?, now())
           on conflict (token) do update set user_id = excluded.user_id, platform = excluded.platform, updated_at = now()',
          [$token, $u['id'], mb_substr((string)input('platform', ''), 0, 20)]);
        json_out(['ok' => true]);
    }],

    ['DELETE', '#^/devices$#', function () {
        $u = auth_user();
        q('delete from device_tokens where token = ? and user_id = ?', [(string)input('token', ''), $u['id']]);
        json_out(['ok' => true]);
    }],

    // ================= Daily challenges =================
    ['GET', '#^/challenges/today$#', function () {
        $u = auth_user();
        $c = todays_challenge();
        $days = q("select day from challenge_done where user_id = ? and day > current_date - 400 order by day desc", [$u['id']])
            ->fetchAll(PDO::FETCH_COLUMN);
        $set = array_flip($days);
        $today = date('Y-m-d');
        $done = isset($set[$today]);
        // السلسلة: أيام ورا بعض لحد النهارده (أو لحد امبارح لو لسه معملهوش النهارده)
        $streak = 0;
        $d = new DateTime($done ? 'today' : 'yesterday');
        while (isset($set[$d->format('Y-m-d')])) {
            $streak++;
            $d->modify('-1 day');
        }
        json_out(['challenge' => $c, 'done' => $done, 'streak' => $streak, 'total_done' => count($days)]);
    }],

    ['POST', '#^/challenges/today/done$#', function () {
        $u = auth_user();
        $c = todays_challenge();
        if (!$c) fail(404, 'مفيش تحدي النهارده');
        q('insert into challenge_done (user_id, challenge_id) values (?, ?) on conflict do nothing', [$u['id'], $c['id']]);
        json_out(['ok' => true], 201);
    }],

    // ================= "شكراً إنك سمعتني" =================
    ['POST', '#^/conversations/(\d+)/thanks$#', function ($p) {
        $u = auth_user();
        $c = conversation_for($u, (int)$p[1]);
        $otherId = $c['user_a'] == $u['id'] ? (int)$c['user_b'] : (int)$c['user_a'];
        // لازم يكون سمعك فعلاً: بعت 3 رسايل على الأقل في المحادثة
        $theirMsgs = (int)q('select count(*) from messages where conversation_id = ? and sender_id = ?', [$c['id'], $otherId])->fetchColumn();
        if ($theirMsgs < 3) fail(422, 'اتكلموا شوية الأول، وبعدين قول شكراً 💜');
        $ins = q('insert into thanks (from_user, to_user, conversation_id) values (?, ?, ?) on conflict do nothing',
                 [$u['id'], $otherId, $c['id']])->rowCount();
        if ($ins) {
            push_to_user($otherId, '💜 شكراً إنك سمعتني', 'حد قالك إن كلامك فرق معاه', ['type' => 'thanks']);
        }
        json_out(['ok' => true, 'thanks_count' => thanks_count($otherId)], 201);
    }],

    ['GET', '#^/listeners/top$#', function () {
        $u = auth_user();
        $rows = q(
            "select u.id, u.nickname, u.avatar, u.avatar_color, u.role, count(t.from_user) as thanks_count
             from thanks t join users u on u.id = t.to_user
             where u.age_group = ? and u.is_banned = false
             group by u.id order by thanks_count desc, u.id limit 10",
            [$u['age_group']]
        )->fetchAll();
        foreach ($rows as &$r) $r['badge'] = badge_for((int)$r['thanks_count']);
        unset($r);
        json_out($rows);
    }],

    // ================= Voice messages (masked) =================
    ['POST', '#^/conversations/(\d+)/voice$#', function ($p) {
        $u = auth_user();
        $c = conversation_for($u, (int)$p[1]);
        $otherId = $c['user_a'] == $u['id'] ? (int)$c['user_b'] : (int)$c['user_a'];
        if (is_blocked_between((int)$u['id'], $otherId)) fail(403, 'مينفعش تبعت رسايل للشخص ده');
        require_private_chat($u, $c);
        if (!voice_allowed($u, $c)) fail(403, 'الرسايل الصوتية متاحة للكبار بس (أو مع الدكتور)');

        $duration = (int)input('duration', 0);
        if ($duration < 1 || $duration > 60) fail(422, 'الرسالة الصوتية من ثانية لـ 60 ثانية');
        $raw = base64_decode((string)input('audio', ''), true);
        if ($raw === false || strlen($raw) < 500) fail(422, 'الصوت مش واضح، سجل تاني');
        if (strlen($raw) > 2_000_000) fail(422, 'الرسالة الصوتية كبيرة أوي');

        $file = mask_voice($raw, (int)$u['id']);
        $id = q("insert into messages (conversation_id, sender_id, body, kind, media_path, duration)
                 values (?, ?, '🎤 رسالة صوتية', 'voice', ?, ?) returning id",
                [$c['id'], $u['id'], $file, $duration])->fetchColumn();
        notify_new_message($u, $otherId, (int)$c['id'], true);
        json_out(['id' => (int)$id], 201);
    }],

    ['GET', '#^/messages/(\d+)/voice$#', function ($p) {
        $u = auth_user();
        $m = q("select m.media_path from messages m join conversations c on c.id = m.conversation_id
                where m.id = ? and m.kind = 'voice' and (c.user_a = ? or c.user_b = ?)",
               [$p[1], $u['id'], $u['id']])->fetchColumn();
        $path = $m ? voice_dir() . '/' . basename($m) : null;
        if (!$path || !is_file($path)) fail(404, 'الرسالة الصوتية مش موجودة');
        header('Content-Type: audio/mp4');
        header('Content-Length: ' . filesize($path));
        header('Cache-Control: private, max-age=86400');
        readfile($path);
        exit;
    }],

    // ================= Bookings (حجز جلسات) =================
    ['GET', '#^/doctors/(\d+)/slots$#', function ($p) {
        auth_user();
        json_out(q(
            "select s.id, s.starts_at from doctor_slots s
             where s.doctor_id = ? and s.starts_at > now() + interval '30 minutes'
               and not exists (select 1 from bookings b where b.slot_id = s.id and b.status <> 'cancelled')
             order by s.starts_at limit 60",
            [$p[1]]
        )->fetchAll());
    }],

    ['POST', '#^/slots/(\d+)/book$#', function ($p) {
        $u = auth_user();
        require_social($u);
        $pdo = db();
        $pdo->beginTransaction();
        $slot = q(
            "select s.*, d.session_price, d.session_minutes, d.full_name
             from doctor_slots s join doctor_profiles d on d.user_id = s.doctor_id
             where s.id = ? for update of s",
            [$p[1]]
        )->fetch();
        if (!$slot) fail(404, 'الميعاد ده مش موجود');
        if ((int)$slot['doctor_id'] === (int)$u['id']) fail(422, 'مينفعش تحجز عند نفسك');
        if (strtotime($slot['starts_at']) < time() + 1800) fail(409, 'الميعاد ده قرب أوي، اختار ميعاد تاني');
        $taken = q("select id, status from bookings where slot_id = ?", [$slot['id']])->fetch();
        if ($taken && $taken['status'] !== 'cancelled') fail(409, 'الميعاد ده اتحجز، اختار ميعاد تاني');

        $price = (int)$slot['session_price'];
        $status = $price > 0 ? 'awaiting_payment' : 'confirmed';
        $note = mb_substr(trim((string)input('note', '')), 0, 500);
        if ($note !== '') $note = clean_message($note);
        if ($taken) {
            // ميعاد اتلغى قبل كده → نعيد استخدامه
            q("update bookings set user_id = ?, doctor_id = ?, price = ?, status = ?, payment_ref = '', note = ?, reminded = false, created_at = now()
               where id = ?", [$u['id'], $slot['doctor_id'], $price, $status, $note, $taken['id']]);
            $bookingId = (int)$taken['id'];
        } else {
            $bookingId = (int)q(
                'insert into bookings (slot_id, user_id, doctor_id, price, status, note) values (?, ?, ?, ?, ?, ?) returning id',
                [$slot['id'], $u['id'], $slot['doctor_id'], $price, $status, $note]
            )->fetchColumn();
        }
        // الجلسة بتتم في محادثة الدكتور
        $a = min((int)$u['id'], (int)$slot['doctor_id']);
        $b = max((int)$u['id'], (int)$slot['doctor_id']);
        $convId = q('select id from conversations where user_a = ? and user_b = ?', [$a, $b])->fetchColumn()
            ?: q('insert into conversations (user_a, user_b, is_doctor) values (?, ?, true) returning id', [$a, $b])->fetchColumn();
        $pdo->commit();

        push_to_user((int)$slot['doctor_id'], '📅 حجز جديد',
            'في حد حجز جلسة ' . date('d/m H:i', strtotime($slot['starts_at'])), ['type' => 'booking']);
        json_out([
            'id'                   => $bookingId,
            'status'               => $status,
            'price'                => $price,
            'conversation_id'      => (int)$convId,
            'payment_instructions' => $price > 0 ? payment_instructions($price, $bookingId) : null,
        ], 201);
    }],

    ['GET', '#^/bookings$#', function () {
        $u = auth_user();
        json_out(q(
            "select b.id, b.status, b.price, b.payment_ref, b.note, s.starts_at, d.session_minutes,
                    d.full_name as doctor_name, d.specialty, b.doctor_id, b.user_id,
                    pu.nickname as patient_nickname, pu.avatar as patient_avatar,
                    (b.doctor_id = ?) as as_doctor,
                    (select c.id from conversations c where c.user_a = least(b.user_id, b.doctor_id) and c.user_b = greatest(b.user_id, b.doctor_id)) as conversation_id
             from bookings b
             join doctor_slots s on s.id = b.slot_id
             join doctor_profiles d on d.user_id = b.doctor_id
             join users pu on pu.id = b.user_id
             where (b.user_id = ? or b.doctor_id = ?) and s.starts_at > now() - interval '7 days'
             order by s.starts_at",
            [$u['id'], $u['id'], $u['id']]
        )->fetchAll());
    }],

    ['POST', '#^/bookings/(\d+)/payment$#', function ($p) {
        $u = auth_user();
        $ref = trim((string)input('payment_ref', ''));
        if (mb_strlen($ref) < 4) fail(422, 'اكتب رقم العملية أو آخر 4 أرقام من التحويل');
        $n = q("update bookings set payment_ref = ? where id = ? and user_id = ? and status = 'awaiting_payment'",
               [mb_substr($ref, 0, 80), $p[1], $u['id']])->rowCount();
        if (!$n) fail(404, 'الحجز مش موجود');
        foreach (q("select id from users where role = 'admin'")->fetchAll(PDO::FETCH_COLUMN) as $aid) {
            push_to_user((int)$aid, '💳 دفع جديد', 'في حجز مستني تأكيد الدفع', ['type' => 'admin_booking']);
        }
        json_out(['ok' => true]);
    }],

    ['POST', '#^/bookings/(\d+)/cancel$#', function ($p) {
        $u = auth_user();
        $b = q('select b.*, s.starts_at from bookings b join doctor_slots s on s.id = b.slot_id
                where b.id = ? and (b.user_id = ? or b.doctor_id = ?)', [$p[1], $u['id'], $u['id']])->fetch();
        if (!$b) fail(404, 'الحجز مش موجود');
        if (in_array($b['status'], ['cancelled', 'done'], true)) fail(409, 'الحجز ده خلص أو اتلغى');
        if (strtotime($b['starts_at']) < time()) fail(409, 'الجلسة بدأت خلاص');
        q("update bookings set status = 'cancelled' where id = ?", [$b['id']]);
        $other = (int)$b['user_id'] === (int)$u['id'] ? (int)$b['doctor_id'] : (int)$b['user_id'];
        push_to_user($other, '📅 جلسة اتلغت', 'جلسة ' . date('d/m H:i', strtotime($b['starts_at'])) . ' اتلغت', ['type' => 'booking']);
        json_out(['ok' => true, 'refund_note' => ($b['status'] === 'confirmed' && (int)$b['price'] > 0)
            ? 'هنتواصل معاك لاسترجاع الفلوس خلال 3 أيام' : null]);
    }],

    // ================= Doctor tools =================
    ['GET', '#^/doctor/slots$#', function () {
        $u = auth_user();
        require_role($u, 'doctor');
        json_out(q(
            "select s.id, s.starts_at, b.id as booking_id, b.status, pu.nickname as patient_nickname
             from doctor_slots s
             left join bookings b on b.slot_id = s.id and b.status <> 'cancelled'
             left join users pu on pu.id = b.user_id
             where s.doctor_id = ? and s.starts_at > now() - interval '1 day'
             order by s.starts_at",
            [$u['id']]
        )->fetchAll());
    }],

    ['POST', '#^/doctor/slots$#', function () {
        $u = auth_user();
        require_role($u, 'doctor');
        $start = strtotime((string)input('starts_at', ''));
        if (!$start || $start < time() + 1800) fail(422, 'اختار ميعاد بعد نص ساعة على الأقل');
        $weeks = max(1, min(8, (int)input('repeat_weeks', 1)));   // نفس الميعاد كل أسبوع
        $added = 0;
        for ($i = 0; $i < $weeks; $i++) {
            $added += q('insert into doctor_slots (doctor_id, starts_at) values (?, to_timestamp(?)) on conflict do nothing',
                        [$u['id'], $start + $i * 7 * 86400])->rowCount();
        }
        json_out(['added' => $added], 201);
    }],

    ['DELETE', '#^/doctor/slots/(\d+)$#', function ($p) {
        $u = auth_user();
        require_role($u, 'doctor');
        if (q("select 1 from bookings where slot_id = ? and status not in ('cancelled')", [$p[1]])->fetchColumn()) {
            fail(409, 'الميعاد ده محجوز، الغي الحجز الأول');
        }
        q('delete from doctor_slots where id = ? and doctor_id = ?', [$p[1], $u['id']]);
        json_out(['ok' => true]);
    }],

    ['PUT', '#^/doctor/profile$#', function () {
        $u = auth_user();
        require_role($u, 'doctor');
        $d = q('select * from doctor_profiles where user_id = ?', [$u['id']])->fetch();
        if (!$d) fail(404, 'ملف الدكتور مش موجود');
        q('update doctor_profiles set available = ?, bio = ?, session_price = ?, session_minutes = ? where user_id = ?', [
            input('available') === null ? ($d['available'] ? 'true' : 'false') : (input('available') ? 'true' : 'false'),
            mb_substr((string)input('bio', $d['bio']), 0, 600),
            max(0, min(5000, (int)input('session_price', $d['session_price']))),
            max(15, min(120, (int)input('session_minutes', $d['session_minutes']))),
            $u['id'],
        ]);
        json_out(['ok' => true]);
    }],

    ['GET', '#^/doctor/profile$#', function () {
        $u = auth_user();
        require_role($u, 'doctor');
        json_out(q('select * from doctor_profiles where user_id = ?', [$u['id']])->fetch() ?: null);
    }],

    // ================= Moderators (مشرفين دواير الأطفال) =================
    ['DELETE', '#^/rooms/(\d+)/messages/(\d+)$#', function ($p) {
        $u = auth_user();
        if (!is_staff($u)) fail(403, 'المشرفين بس يقدروا يمسحوا رسايل');
        room_for($u, (int)$p[1]);
        q('delete from room_messages where id = ? and room_id = ?', [$p[2], $p[1]]);
        json_out(['ok' => true]);
    }],

    ['POST', '#^/mod/users/(\d+)/mute$#', function ($p) {
        $u = auth_user();
        if (!is_staff($u)) fail(403, 'المشرفين بس');
        $hours = max(1, min(168, (int)input('hours', 24)));
        q("update users set muted_until = now() + make_interval(hours => ?) where id = ? and role = 'user'", [$hours, $p[1]]);
        json_out(['ok' => true]);
    }],

    // ================= Parental consent (صفحة ويب لولي الأمر) =================
    ['GET', '#^/consent/([a-f0-9]{8})$#', function ($p) {
        $kid = q("select nickname, birth_year, parent_consent from users where consent_code = ? and age_group = 'kids'", [$p[1]])->fetch();
        consent_page($kid ?: null, $p[1]);
    }],

    ['POST', '#^/consent/([a-f0-9]{8})$#', function ($p) {
        $kid = q("select id, nickname, parent_consent from users where consent_code = ? and age_group = 'kids'", [$p[1]])->fetch();
        if (!$kid) consent_page(null, $p[1]);
        $decision = $_POST['decision'] ?? '';
        $name = mb_substr(trim((string)($_POST['parent_name'] ?? '')), 0, 80);
        $relation = mb_substr(trim((string)($_POST['relation'] ?? '')), 0, 40);
        if ($decision === 'approve') {
            if ($name === '' || empty($_POST['agree'])) consent_page($kid, $p[1], 'اكتب اسمك ووافق على الشروط الأول');
            q('update users set parent_consent = true, consent_by = ?, consent_at = now() where id = ?', [$name . ' (' . $relation . ')', $kid['id']]);
            consent_page(null, $p[1], null, '✅ شكراً! ' . htmlspecialchars($kid['nickname']) . ' يقدر دلوقتي يستخدم ونس بأمان.');
        }
        if ($decision === 'reject') {
            if (empty($_POST['confirm_reject'])) consent_page($kid, $p[1], 'علّم على "مش موافق" الأول عشان نتأكد');
            q('delete from users where id = ?', [$kid['id']]);
            consent_page(null, $p[1], null, 'تم مسح الحساب وكل بياناته. شكراً لاهتمامك 💜');
        }
        consent_page($kid, $p[1]);
    }],
];

// ---------------- helpers ----------------

function todays_challenge(): ?array
{
    $count = (int)q('select count(*) from challenges')->fetchColumn();
    if (!$count) return null;
    $offset = ((int)date('z') + (int)date('Y')) % $count;
    return q('select * from challenges order by id offset ? limit 1', [$offset])->fetch() ?: null;
}

function moderator_online(): bool
{
    return (bool)q("select 1 from users where role in ('moderator','admin') and is_banned = false
                    and last_seen > now() - interval '15 minutes' limit 1")->fetchColumn();
}

function kids_rooms_need_moderator(): bool
{
    return env('KIDS_ROOMS_REQUIRE_MODERATOR', 'true') !== 'false';
}

/** الدايرة لازم تكون لنفس الفئة العمرية، والمشرفين يقدروا يدخلوا دواير الأطفال */
function room_for(array $u, int $id): array
{
    $room = q('select * from rooms where id = ?', [$id])->fetch();
    if (!$room) fail(404, 'الدايرة دي مش موجودة');
    $allowed = $room['age_group'] === $u['age_group'] || (is_staff($u) && $room['age_group'] === 'kids');
    if (!$allowed) fail(404, 'الدايرة دي مش موجودة');
    require_social($u);
    return $room;
}

function require_private_chat(array $u, array $c): void
{
    if ($u['age_group'] === 'kids' && !db_bool($c['is_doctor'])) fail(403, 'عشان أمانك، مفيش رسايل خاصة للأطفال 💜');
    require_social($u);
    require_not_muted($u);
}

function voice_allowed(array $u, array $c): bool
{
    if (!voice_enabled()) return false;
    return $u['age_group'] === 'adults' || db_bool($c['is_doctor']);
}

function notify_new_message(array $from, int $toId, int $conversationId, bool $voice = false): void
{
    $title = $from['role'] === 'doctor' ? '🩺 الدكتور رد عليك' : '💌 رسالة جديدة';
    $body = $voice ? $from['nickname'] . ' بعتلك رسالة صوتية 🎤' : $from['nickname'] . ' رد عليك';
    push_to_user($toId, $title, $body, ['type' => 'conversation', 'conversation_id' => $conversationId]);
}

function payment_instructions(int $price, int $bookingId): string
{
    $tpl = env('PAYMENT_INSTRUCTIONS', 'حوّل {price} جنيه على InstaPay أو فودافون كاش، واكتب رقم العملية في التطبيق. رقم الحجز: {id}');
    return strtr($tpl, ['{price}' => (string)$price, '{id}' => (string)$bookingId]);
}

// ---------------- voice masking (ffmpeg) ----------------

function voice_dir(): string
{
    $dir = env('VOICE_DIR') ?: dirname(__DIR__) . '/storage/voice';
    if (!is_dir($dir)) @mkdir($dir, 0700, true);
    return $dir;
}

function ffmpeg_bin(): string
{
    return env('FFMPEG_PATH', 'ffmpeg');
}

function voice_enabled(): bool
{
    static $ok = null;
    if ($ok === null) {
        if (env('VOICE_MESSAGES', 'on') === 'off') return $ok = false;
        exec(escapeshellarg(ffmpeg_bin()) . ' -version 2>&1', $out, $code);
        $ok = $code === 0;
    }
    return $ok;
}

/**
 * بيغير طبقة الصوت عشان محدش يعرف صاحبه. الصوت الأصلي بيتمسح فوراً
 * ومبيتحفظش أبداً؛ لو ffmpeg فشل الرسالة مبتتبعتش.
 */
function mask_voice(string $raw, int $userId): string
{
    if (!voice_enabled()) fail(503, 'الرسايل الصوتية مش متاحة دلوقتي');
    $in = tempnam(sys_get_temp_dir(), 'wv_in');
    file_put_contents($in, $raw);
    $name = bin2hex(random_bytes(16)) . '.m4a';
    $out = voice_dir() . '/' . $name;

    // كل مستخدم بياخد طبقة ثابتة (أتخن أو أرفع) عشان صوته يفضل مميز في المحادثة من غير ما يتعرف
    $factors = [0.74, 0.80, 1.22, 1.30];
    $f = $factors[$userId % count($factors)];
    $filter = sprintf('asetrate=44100*%.2f,aresample=44100,atempo=%.4f,highpass=f=120,lowpass=f=6500', $f, 1 / $f);
    $cmd = sprintf('%s -y -hide_banner -loglevel error -i %s -map_metadata -1 -af %s -ac 1 -c:a aac -b:a 48k -t 61 %s 2>&1',
        escapeshellarg(ffmpeg_bin()), escapeshellarg($in), escapeshellarg($filter), escapeshellarg($out));
    exec($cmd, $log, $code);
    @unlink($in);
    if ($code !== 0 || !is_file($out) || filesize($out) < 200) {
        @unlink($out);
        error_log('[WANAS] ffmpeg failed: ' . implode("\n", $log));
        fail(422, 'معرفناش نعالج الصوت، سجل تاني');
    }
    return $name;
}

// ---------------- consent page ----------------

function consent_page(?array $kid, string $code, ?string $error = null, ?string $done = null): never
{
    http_response_code($kid || $done ? 200 : 404);
    header('Content-Type: text/html; charset=utf-8');
    header("Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'");
    $e = fn($s) => htmlspecialchars((string)$s, ENT_QUOTES, 'UTF-8');
    echo '<!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>ونس — موافقة ولي الأمر</title><style>
body{font-family:Tahoma,system-ui,sans-serif;background:#FFF8F1;color:#343044;margin:0;padding:24px;line-height:1.8}
.card{max-width:560px;margin:auto;background:#fff;border-radius:22px;padding:24px;box-shadow:0 4px 20px rgba(101,86,168,.12)}
h1{color:#6556A8;font-size:24px;margin-top:0}ul{padding-right:20px}input[type=text],select{width:100%;padding:12px;border:1.5px solid #E8DFF5;border-radius:14px;font:inherit;box-sizing:border-box;margin:6px 0 12px}
button{border:0;border-radius:14px;padding:14px 18px;font:inherit;font-weight:700;cursor:pointer;width:100%;margin-top:8px}
.ok{background:#6556A8;color:#fff}.no{background:#fff;color:#c0392b;border:1.5px solid #f3c1bb}.err{background:#fdecea;color:#c0392b;padding:10px 14px;border-radius:12px}
</style></head><body><div class="card">';
    if ($done) {
        echo '<h1>ونس 💜</h1><p>' . $done . '</p>';
    } elseif (!$kid) {
        echo '<h1>اللينك ده مش شغال</h1><p>ممكن يكون الحساب اتمسح أو اللينك غلط.</p>';
    } elseif (db_bool($kid['parent_consent'])) {
        echo '<h1>تمت الموافقة قبل كده ✅</h1><p>حساب <b>' . $e($kid['nickname']) . '</b> متفعل.</p>';
    } else {
        $age = (int)date('Y') - (int)$kid['birth_year'];
        echo '<h1>موافقة ولي الأمر</h1>
<p>ابنك/بنتك (' . $age . ' سنة) عمل حساب على <b>ونس</b> باسم مستعار: <b>' . $e($kid['nickname']) . '</b></p>
<p>ونس تطبيق بيساعد اللي حاسين بالوحدة يتكلموا مع ناس في سنهم من غير ما حد يعرف هويتهم. عشان أمان الأطفال:</p>
<ul>
<li>الأطفال (8-12) بيتكلموا مع أطفال بس، في دواير جماعية <b>وفيها مشرف</b>.</li>
<li><b>مفيش رسايل خاصة</b> للأطفال مع أي حد (غير الدكتور النفسي لو حبيت).</li>
<li>ممنوع تبادل أرقام أو لينكات أو صور، والشتايم والتنمر بيتمنعوا تلقائي.</li>
<li>مفيش خروجات أو مقابلات للأطفال.</li>
<li>لو الطفل كتب كلام يقلق، بيظهرله أرقام المساعدة وبيوصل تنبيه للمشرفين.</li>
</ul>';
        if ($error) echo '<p class="err">' . $e($error) . '</p>';
        echo '<form method="post">
<label>اسمك</label><input type="text" name="parent_name" required maxlength="80">
<label>صلة القرابة</label><select name="relation"><option>الأب</option><option>الأم</option><option>ولي أمر آخر</option></select>
<label><input type="checkbox" name="agree" value="1"> أنا ولي أمر الطفل وموافق إنه يستخدم ونس بالشروط دي</label>
<button class="ok" name="decision" value="approve">موافق ✅</button>
<hr style="border:0;border-top:1px solid #E8DFF5;margin:20px 0">
<label><input type="checkbox" name="confirm_reject" value="1"> مش موافق، وعايز الحساب وكل بياناته يتمسحوا نهائياً</label>
<button class="no" name="decision" value="reject" formnovalidate>امسح الحساب</button>
</form>';
    }
    echo '</div></body></html>';
    exit;
}
