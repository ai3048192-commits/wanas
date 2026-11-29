<?php
declare(strict_types=1);

/**
 * ونس — المرحلة التانية
 *  1) مش لوحدك: أنا كمان، رسالة لحد غريب، رسالة لنفسك، قصص نجاة، ساعة ونس، التحدي الأسبوعي
 *  2) دعم نفسي أعمق: اختبارات UCLA-3 و GAD-7، مكتبة المحتوى، التقرير الشهري
 *     (خطة الأمان والأصوات الهادية والتأملات محفوظة على الموبايل بس)
 *  3) أمان وثقة: الونيس الموثوق، ساعات المراقبة الليلية، فترة تهدئة للجداد
 *     (قفل التطبيق وزر الهروب على الموبايل بس)
 *  4) انتشار واستمرارية: الشراكات، ونس+ والتبرع، اللهجات، تحليلات الإدارة
 */

const PLUS_AVATARS = ['🦊', '🐼', '🐳', '🦉', '🌈', '🪐', '🍀', '🌺', '🐢', '🎈', '🧸', '🪁'];
const DIALECTS = ['eg', 'gulf', 'levant', 'en'];
const K_ANON = 5;   // أقل عدد يظهر في التحليلات، أقل من كده بيتخفي

return [

    // =====================================================================
    //  إعدادات المستخدم (اللهجة، ونس+، فترة التهدئة، الونيس الموثوق)
    // =====================================================================
    ['GET', '#^/me/prefs$#', function () {
        $u = auth_user();
        json_out(user_prefs($u));
    }],

    ['PUT', '#^/me/prefs$#', function () {
        $u = auth_user();
        $dialect = input_str('dialect', 10, false, (string)$u['dialect']);
        if (!in_array($dialect, DIALECTS, true)) fail(422, 'اللهجة دي مش متاحة');
        q('update users set dialect = ? where id = ?', [$dialect, $u['id']]);

        $avatar = input_str('avatar', 16);
        if ($avatar !== '') {
            if (!in_array($avatar, PLUS_AVATARS, true)) fail(422, 'الأفاتار ده مش موجود');
            if (!is_plus($u)) fail(403, 'الأفاتار ده لمشتركين ونس+ 💜');
            q('update users set avatar = ? where id = ?', [$avatar, $u['id']]);
        }
        json_out(['ok' => true]);
    }],

    ['GET', '#^/meta/avatars/plus$#', fn() => json_out(PLUS_AVATARS)],

    // مختصر للرئيسية: كل حاجة جديدة في طلب واحد
    ['GET', '#^/home/extras$#', function () {
        $u = auth_user();
        deliver_kind_letter($u);
        $hour = wanas_hour($u);
        json_out([
            'wanas_hour'      => $hour,
            'letters_arrived' => (int)q('select count(*) from future_letters where user_id = ? and deliver_at <= now() and opened_at is null', [$u['id']])->fetchColumn(),
            'kind_unread'     => (int)q("select count(*) from kind_letters where recipient_id = ? and delivered_at > now() - interval '3 days' and felt_at is null and hidden = false", [$u['id']])->fetchColumn(),
            'metoo_today'     => (int)q("select count(*) from metoo_reactions r join metoo_posts p on p.id = r.post_id where p.user_id = ? and r.created_at > now() - interval '1 day'", [$u['id']])->fetchColumn(),
            'night'           => night_info($u),
            'weekly'          => current_weekly(),
            'show_monthly'    => (int)local_now()->format('j') <= 5,   // أول 5 أيام في الشهر نعرض تقرير الشهر اللي فات
            'cooldown'        => cooldown_info($u),
        ]);
    }],

    // =====================================================================
    //  1) "أنا كمان 🤍"
    // =====================================================================
    ['GET', '#^/metoo$#', function () {
        $u = auth_user();
        $before = input_int('before', 0, 0);
        $rows = q(
            "select p.id, p.body, p.created_at, (p.user_id = ?) as mine,
                    (select count(*) from metoo_reactions r where r.post_id = p.id) as count,
                    exists(select 1 from metoo_reactions r where r.post_id = p.id and r.user_id = ?) as felt
             from metoo_posts p
             where p.age_group = ? and p.hidden = false and (? = 0 or p.id < ?)
               and not exists (select 1 from blocks b where b.blocker_id = ? and b.blocked_id = p.user_id)
             order by p.id desc limit 30",
            [$u['id'], $u['id'], $u['age_group'], $before, $before, $u['id']]
        )->fetchAll();
        json_out($rows);   // مفيش اسم ولا أفاتار: الكلام بس
    }],

    ['POST', '#^/metoo$#', function () {
        $u = auth_user();
        require_social($u);
        require_not_muted($u);
        throttle('metoo:' . $u['id'], 5, 86400);
        $body = clean_message(input_str('body', 400, true));
        if (mb_strlen($body) < 5) fail(422, 'اكتب جملة قصيرة توصف إحساسك');
        if (mb_strlen($body) > 140) fail(422, 'خليها جملة قصيرة (لحد 140 حرف)');
        $crisis = moderate_message($u, $body, 'metoo');
        $id = q('insert into metoo_posts (user_id, body, age_group) values (?, ?, ?) returning id', [$u['id'], $body, $u['age_group']])->fetchColumn();
        json_out(['id' => (int)$id, 'crisis' => $crisis], 201);
    }],

    ['POST', '#^/metoo/(\d+)/react$#', function ($p) {
        $u = auth_user();
        $post = q('select id, user_id, age_group from metoo_posts where id = ? and hidden = false', [$p[1]])->fetch();
        if (!$post || $post['age_group'] !== $u['age_group']) fail(404, 'الجملة دي مش موجودة');
        $removed = q('delete from metoo_reactions where post_id = ? and user_id = ?', [$p[1], $u['id']])->rowCount();
        if (!$removed) {
            q('insert into metoo_reactions (post_id, user_id) values (?, ?) on conflict do nothing', [$p[1], $u['id']]);
            $n = (int)q('select count(*) from metoo_reactions where post_id = ?', [$p[1]])->fetchColumn();
            if ((int)$post['user_id'] !== (int)$u['id'] && in_array($n, [1, 10, 50, 100, 300, 1000], true)) {
                push_to_user((int)$post['user_id'], '🤍 أنا كمان', "$n شخص حاسين زيك بالظبط. إنت مش لوحدك.", ['type' => 'metoo']);
            }
        }
        $count = (int)q('select count(*) from metoo_reactions where post_id = ?', [$p[1]])->fetchColumn();
        json_out(['felt' => !$removed, 'count' => $count]);
    }],

    ['POST', '#^/metoo/(\d+)/report$#', function ($p) {
        $u = auth_user();
        $post = q('select id, user_id, body from metoo_posts where id = ?', [$p[1]])->fetch();
        if (!$post) fail(404, 'الجملة دي مش موجودة');
        q('insert into metoo_reports (post_id, user_id) values (?, ?) on conflict do nothing', [$p[1], $u['id']]);
        $n = (int)q('select count(*) from metoo_reports where post_id = ?', [$p[1]])->fetchColumn();
        if ($n >= 3) q('update metoo_posts set hidden = true where id = ?', [$p[1]]);
        json_out(['ok' => true]);
    }],

    ['DELETE', '#^/metoo/(\d+)$#', function ($p) {
        $u = auth_user();
        q('delete from metoo_posts where id = ? and user_id = ?', [$p[1], $u['id']]);
        json_out(['ok' => true]);
    }],

    // =====================================================================
    //  1) رسالة لحد غريب مزاجه وحش النهارده
    // =====================================================================
    ['POST', '#^/kind-letters$#', function () {
        $u = auth_user();
        require_social($u);
        require_not_muted($u);
        throttle('kind:' . $u['id'], 3, 86400);
        $body = clean_message(input_str('body', 1200, true));
        if (mb_strlen($body) < 15) fail(422, 'اكتب كلمتين أكتر… الرسالة دي هتفرق مع حد');
        if (mb_strlen($body) > 500) fail(422, 'خليها لحد 500 حرف');
        $crisis = moderate_message($u, $body, 'kind_letter');
        $id = q('insert into kind_letters (sender_id, body, age_group) values (?, ?, ?) returning id', [$u['id'], $body, $u['age_group']])->fetchColumn();
        json_out(['id' => (int)$id, 'crisis' => $crisis], 201);
    }],

    ['GET', '#^/kind-letters/inbox$#', function () {
        $u = auth_user();
        deliver_kind_letter($u);
        json_out(q(
            "select id, body, delivered_at, (felt_at is not null) as felt from kind_letters
             where recipient_id = ? and hidden = false order by delivered_at desc limit 30",
            [$u['id']]
        )->fetchAll());
    }],

    ['GET', '#^/kind-letters/sent$#', function () {
        $u = auth_user();
        json_out(q(
            "select id, body, created_at,
                    case when felt_at is not null then 'felt' when recipient_id is not null then 'delivered' else 'waiting' end as status
             from kind_letters where sender_id = ? order by id desc limit 30",
            [$u['id']]
        )->fetchAll());
    }],

    ['POST', '#^/kind-letters/(\d+)/felt$#', function ($p) {
        $u = auth_user();
        $l = q('select id, sender_id from kind_letters where id = ? and recipient_id = ? and felt_at is null', [$p[1], $u['id']])->fetch();
        if ($l) {
            q('update kind_letters set felt_at = now() where id = ?', [$l['id']]);
            push_to_user((int)$l['sender_id'], '💌 رسالتك وصلت', 'حد غريب قرا رسالتك وقال إنها فرقت معاه 🤍', ['type' => 'kind_letter']);
        }
        json_out(['ok' => true]);
    }],

    ['POST', '#^/kind-letters/(\d+)/report$#', function ($p) {
        $u = auth_user();
        $l = q('select id, sender_id, body from kind_letters where id = ? and recipient_id = ?', [$p[1], $u['id']])->fetch();
        if (!$l) fail(404, 'الرسالة مش موجودة');
        q('update kind_letters set hidden = true where id = ?', [$l['id']]);
        q('insert into reports (reporter_id, reported_user_id, context, reason) values (?, ?, ?, ?)',
          [$u['id'], $l['sender_id'], 'kind_letter: ' . mb_substr($l['body'], 0, 900), 'رسالة لحد غريب غير لائقة']);
        json_out(['ok' => true], 201);
    }],

    // =====================================================================
    //  1) رسالة لنفسك بعد شهر
    // =====================================================================
    ['POST', '#^/future-letters$#', function () {
        $u = auth_user();
        throttle('future:' . $u['id'], 5, 86400);
        $body = clean_text(input('body', ''), 3000, true);
        if (mb_strlen($body) < 10) fail(422, 'اكتب لنفسك شوية كلام');
        $days = input_int('days', 30);
        if (!in_array($days, [7, 30, 90], true)) $days = 30;
        $mood = input_int('mood', 0, 0, 5);
        $crisis = moderate_message($u, $body, 'future_letter');
        $id = q("insert into future_letters (user_id, body, mood, deliver_at) values (?, ?, ?, now() + make_interval(days => ?)) returning id",
                [$u['id'], $body, $mood ?: null, $days])->fetchColumn();
        json_out(['id' => (int)$id, 'crisis' => $crisis], 201);
    }],

    ['GET', '#^/future-letters$#', function () {
        $u = auth_user();
        $rows = q('select id, body, mood, deliver_at, opened_at, created_at, (deliver_at <= now()) as arrived
                   from future_letters where user_id = ? order by deliver_at desc', [$u['id']])->fetchAll();
        foreach ($rows as &$r) {
            if (!db_bool($r['arrived'])) $r['body'] = null;   // مقفولة لحد ميعادها
        }
        unset($r);
        json_out($rows);
    }],

    ['POST', '#^/future-letters/(\d+)/open$#', function ($p) {
        $u = auth_user();
        $r = q('select id, body, mood, created_at from future_letters where id = ? and user_id = ? and deliver_at <= now()', [$p[1], $u['id']])->fetch();
        if (!$r) fail(404, 'الرسالة لسه ما وصلتش');
        q('update future_letters set opened_at = coalesce(opened_at, now()) where id = ?', [$r['id']]);
        $nowMood = q('select mood from moods where user_id = ? order by id desc limit 1', [$u['id']])->fetchColumn();
        json_out($r + ['mood_now' => $nowMood === false ? null : (int)$nowMood]);
    }],

    ['DELETE', '#^/future-letters/(\d+)$#', function ($p) {
        $u = auth_user();
        q('delete from future_letters where id = ? and user_id = ?', [$p[1], $u['id']]);
        json_out(['ok' => true]);
    }],

    // =====================================================================
    //  1) قصص نجاة (بعد مراجعة الإدارة)
    // =====================================================================
    ['GET', '#^/stories$#', function () {
        $u = auth_user();
        json_out(q(
            "select s.id, s.title, s.body, s.created_at,
                    case when s.show_nickname then u.nickname else null end as nickname
             from stories s join users u on u.id = s.user_id
             where s.status = 'approved' and s.age_group = ? order by s.id desc limit 50",
            [$u['age_group']]
        )->fetchAll());
    }],

    ['GET', '#^/stories/mine$#', function () {
        $u = auth_user();
        json_out(q('select id, title, status, created_at from stories where user_id = ? order by id desc', [$u['id']])->fetchAll());
    }],

    ['POST', '#^/stories$#', function () {
        $u = auth_user();
        throttle('story:' . $u['id'], 3, 86400 * 7);
        $title = clean_message(input_str('title', 200));
        $body  = clean_text(input('body', ''), 4000, true);
        if (mb_strlen($title) < 4) fail(422, 'اكتب عنوان للقصة');
        if (mb_strlen($body) < 80) fail(422, 'احكي أكتر شوية… إزاي عدّيت؟ (80 حرف على الأقل)');
        $body = clean_message(mb_substr($body, 0, 1000)) . (mb_strlen($body) > 1000 ? mask_bad_words(mb_substr($body, 1000)) : '');
        $crisis = moderate_message($u, $body, 'story');
        q('insert into stories (user_id, title, body, age_group, show_nickname) values (?, ?, ?, ?, ?)',
          [$u['id'], $title, $body, $u['age_group'], db_bool(input('show_nickname', false)) ? 'true' : 'false']);
        json_out(['ok' => true, 'crisis' => $crisis], 201);
    }],

    // =====================================================================
    //  1) ساعة ونس
    // =====================================================================
    ['GET', '#^/wanas-hour$#', function () {
        $u = auth_user();
        json_out(wanas_hour($u));
    }],

    // =====================================================================
    //  1) التحدي الأسبوعي الجماعي
    // =====================================================================
    ['GET', '#^/weekly$#', function () {
        $u = auth_user();
        $c = current_weekly();
        if (!$c) json_out(['challenge' => null, 'entries' => []]);
        $rows = q(
            "select e.id, e.body, e.created_at, e.status, (e.photo_path is not null) as has_photo, (e.user_id = ?) as mine,
                    u.nickname, u.avatar, u.avatar_color,
                    (select count(*) from weekly_hearts h where h.entry_id = e.id) as hearts,
                    exists(select 1 from weekly_hearts h where h.entry_id = e.id and h.user_id = ?) as hearted
             from weekly_entries e join users u on u.id = e.user_id
             where e.week_start = ? and e.age_group = ? and (e.status = 'visible' or e.user_id = ?)
               and not exists (select 1 from blocks b where b.blocker_id = ? and b.blocked_id = e.user_id)
             order by e.id desc limit 100",
            [$u['id'], $u['id'], $c['week_start'], $u['age_group'], $u['id'], $u['id']]
        )->fetchAll();
        json_out(['challenge' => $c, 'entries' => $rows, 'photos_allowed' => $u['age_group'] !== 'kids']);
    }],

    // multipart/form-data: body + photo (اختياري)
    ['POST', '#^/weekly/entries$#', function () {
        $u = auth_user();
        require_social($u);
        require_not_muted($u);
        throttle('weekly:' . $u['id'], 3, 86400 * 7);
        $c = current_weekly();
        if (!$c) fail(404, 'مفيش تحدي الأسبوع ده');

        $raw = $_POST['body'] ?? input('body', '');
        $text = clean_text($raw, 600, true);
        $hasPhoto = isset($_FILES['photo']) && $_FILES['photo']['error'] !== UPLOAD_ERR_NO_FILE;
        if ($text === '' && !$hasPhoto) fail(422, 'اكتب حاجة أو ضيف صورة');
        if ($text !== '') {
            $text = clean_message($text);
            moderate_message($u, $text, 'weekly');
        }

        $photo = null;
        if ($hasPhoto) {
            if ($u['age_group'] === 'kids') fail(403, 'عشان أمانك، الصور مش متاحة للأطفال. اكتب بالكلام 💜');
            $photo = save_photo($_FILES['photo']);
        }
        // الصور بتستنى مراجعة المشرفين قبل ما تظهر (ممكن يبان فيها وش أو عنوان)
        $status = $photo ? 'pending' : 'visible';
        $id = q('insert into weekly_entries (user_id, challenge_id, week_start, age_group, body, photo_path, status)
                 values (?, ?, ?, ?, ?, ?, ?) returning id',
                [$u['id'], $c['id'], $c['week_start'], $u['age_group'], $text, $photo, $status])->fetchColumn();
        json_out(['id' => (int)$id, 'status' => $status], 201);
    }],

    ['POST', '#^/weekly/entries/(\d+)/heart$#', function ($p) {
        $u = auth_user();
        $e = q("select id, age_group from weekly_entries where id = ? and status = 'visible'", [$p[1]])->fetch();
        if (!$e || $e['age_group'] !== $u['age_group']) fail(404, 'المشاركة مش موجودة');
        $removed = q('delete from weekly_hearts where entry_id = ? and user_id = ?', [$p[1], $u['id']])->rowCount();
        if (!$removed) q('insert into weekly_hearts (entry_id, user_id) values (?, ?) on conflict do nothing', [$p[1], $u['id']]);
        json_out(['hearted' => !$removed, 'hearts' => (int)q('select count(*) from weekly_hearts where entry_id = ?', [$p[1]])->fetchColumn()]);
    }],

    ['POST', '#^/weekly/entries/(\d+)/report$#', function ($p) {
        $u = auth_user();
        q('insert into weekly_reports (entry_id, user_id) values (?, ?) on conflict do nothing', [$p[1], $u['id']]);
        if ((int)q('select count(*) from weekly_reports where entry_id = ?', [$p[1]])->fetchColumn() >= 3) {
            q("update weekly_entries set status = 'hidden' where id = ?", [$p[1]]);
        }
        json_out(['ok' => true]);
    }],

    ['DELETE', '#^/weekly/entries/(\d+)$#', function ($p) {
        $u = auth_user();
        $path = q('delete from weekly_entries where id = ? and user_id = ? returning photo_path', [$p[1], $u['id']])->fetchColumn();
        if ($path) @unlink(upload_dir() . '/' . basename($path));
        json_out(['ok' => true]);
    }],

    ['GET', '#^/weekly/entries/(\d+)/photo$#', function ($p) {
        $u = auth_user();
        $e = q('select photo_path, status, user_id, age_group from weekly_entries where id = ?', [$p[1]])->fetch();
        $canSee = $e && $e['photo_path'] && (
            ($e['status'] === 'visible' && $e['age_group'] === $u['age_group'])
            || (int)$e['user_id'] === (int)$u['id'] || is_staff($u));
        $file = $canSee ? upload_dir() . '/' . basename($e['photo_path']) : null;
        if (!$file || !is_file($file)) fail(404, 'الصورة مش موجودة');
        header('Content-Type: image/jpeg');
        header('Content-Length: ' . filesize($file));
        header('Cache-Control: private, max-age=86400');
        readfile($file);
        exit;
    }],

    // =====================================================================
    //  2) اختبارات بسيطة معروفة علمياً — مش تشخيص
    // =====================================================================
    ['POST', '#^/assessments$#', function () {
        $u = auth_user();
        $kind = input_str('kind', 10);
        $answers = input('answers');
        if (!is_array($answers)) fail(422, 'جاوب على كل الأسئلة');
        $answers = array_values(array_map('intval', $answers));
        $res = score_assessment($kind, $answers);
        q('insert into assessments (user_id, kind, score, level) values (?, ?, ?, ?)', [$u['id'], $kind, $res['score'], $res['level']]);
        json_out($res, 201);
    }],

    ['GET', '#^/assessments$#', function () {
        $u = auth_user();
        json_out(q('select kind, score, level, created_at from assessments where user_id = ? order by id desc limit 30', [$u['id']])->fetchAll());
    }],

    // =====================================================================
    //  2) مكتبة المحتوى
    // =====================================================================
    ['GET', '#^/content$#', function () {
        $u = auth_user();
        $topic = input_str('topic', 20);
        $lang = $u['dialect'] === 'en' ? 'en' : 'ar';
        $rows = q(
            "select id, kind, topic, title, summary, body, url, minutes from content_items
             where (? = '' or topic = ?) and (lang = ? or lang = 'ar')
             order by (lang = ?) desc, id",
            [$topic, $topic, $lang, $lang]
        )->fetchAll();
        json_out($rows);
    }],

    // =====================================================================
    //  2) تقرير شهري لطيف
    // =====================================================================
    ['GET', '#^/me/monthly$#', function () {
        $u = auth_user();
        $tz = app_tz();
        $month = input_str('month', 7);
        if (!preg_match('/^\d{4}-\d{2}$/', $month)) {
            // أول 5 أيام في الشهر → الشهر اللي فات، غير كده → الشهر الحالي
            $d = local_now();
            if ((int)$d->format('j') <= 5) $d->modify('first day of last month');
            $month = $d->format('Y-m');
        }
        $start = new DateTime($month . '-01 00:00:00', $tz);
        $end = (clone $start)->modify('+1 month');
        $prev = (clone $start)->modify('-1 month');
        $s = $start->format(DATE_ATOM); $e = $end->format(DATE_ATOM); $ps = $prev->format(DATE_ATOM);
        $id = $u['id'];

        $people = (int)q(
            'select count(distinct case when c.user_a = ? then c.user_b else c.user_a end)
             from messages m join conversations c on c.id = m.conversation_id
             where m.sender_id = ? and m.created_at >= ? and m.created_at < ?',
            [$id, $id, $s, $e])->fetchColumn();
        $msgs = (int)q('select (select count(*) from messages where sender_id = ? and created_at >= ? and created_at < ?)
                             + (select count(*) from room_messages where user_id = ? and created_at >= ? and created_at < ?)',
                       [$id, $s, $e, $id, $s, $e])->fetchColumn();
        $rooms = (int)q('select count(distinct room_id) from room_messages where user_id = ? and created_at >= ? and created_at < ?', [$id, $s, $e])->fetchColumn();
        $moodNow = q('select avg(mood) from moods where user_id = ? and created_at >= ? and created_at < ?', [$id, $s, $e])->fetchColumn();
        $moodPrev = q('select avg(mood) from moods where user_id = ? and created_at >= ? and created_at < ?', [$id, $ps, $s])->fetchColumn();
        $moodDays = (int)q('select count(distinct created_at::date) from moods where user_id = ? and created_at >= ? and created_at < ?', [$id, $s, $e])->fetchColumn();
        $metooGot = (int)q('select count(*) from metoo_reactions r join metoo_posts p on p.id = r.post_id where p.user_id = ? and r.created_at >= ? and r.created_at < ?', [$id, $s, $e])->fetchColumn();
        $metooGave = (int)q('select count(*) from metoo_reactions where user_id = ? and created_at >= ? and created_at < ?', [$id, $s, $e])->fetchColumn();
        $letters = (int)q('select count(*) from kind_letters where sender_id = ? and created_at >= ? and created_at < ?', [$id, $s, $e])->fetchColumn();
        $lettersFelt = (int)q('select count(*) from kind_letters where sender_id = ? and felt_at >= ? and felt_at < ?', [$id, $s, $e])->fetchColumn();
        $thanks = (int)q('select count(*) from thanks where to_user = ? and created_at >= ? and created_at < ?', [$id, $s, $e])->fetchColumn();
        $challenges = (int)q('select count(*) from challenge_done where user_id = ? and day >= ?::date and day < ?::date', [$id, $start->format('Y-m-d'), $end->format('Y-m-d')])->fetchColumn();

        $change = null;
        if ($moodNow !== null && $moodPrev !== null && (float)$moodPrev > 0) {
            $change = (int)round(((float)$moodNow - (float)$moodPrev) / (float)$moodPrev * 100);
        }
        json_out([
            'month'           => $month,
            'people_talked'   => $people,
            'messages'        => $msgs,
            'rooms'           => $rooms,
            'mood_avg'        => $moodNow === null ? null : round((float)$moodNow, 1),
            'mood_prev_avg'   => $moodPrev === null ? null : round((float)$moodPrev, 1),
            'mood_change_pct' => $change,
            'mood_days'       => $moodDays,
            'metoo_received'  => $metooGot,
            'metoo_given'     => $metooGave,
            'letters_sent'    => $letters,
            'letters_felt'    => $lettersFelt,
            'thanks_received' => $thanks,
            'challenges_done' => $challenges,
        ]);
    }],

    // =====================================================================
    //  3) "الونيس الموثوق"
    // =====================================================================
    ['GET', '#^/trusted$#', function () {
        $u = auth_user();
        $app = q('select quiz_score, status, created_at from trusted_applications where user_id = ?', [$u['id']])->fetch();
        json_out([
            'is_trusted'  => db_bool($u['is_trusted']),
            'application' => $app ?: null,
            'eligibility' => trusted_eligibility($u),
            'quiz'        => array_map(fn($q) => ['q' => $q['q'], 'options' => $q['options']], TRUSTED_QUIZ),
        ]);
    }],

    ['POST', '#^/trusted/apply$#', function () {
        $u = auth_user();
        if (db_bool($u['is_trusted'])) fail(409, 'إنت ونيس موثوق بالفعل 🎧');
        throttle('trusted:' . $u['id'], 3, 86400);
        $answers = input('answers');
        if (!is_array($answers) || count($answers) !== count(TRUSTED_QUIZ)) fail(422, 'جاوب على كل الأسئلة');
        $score = 0;
        foreach (TRUSTED_QUIZ as $i => $q) if ((int)($answers[$i] ?? -1) === $q['answer']) $score++;
        $pass = count(TRUSTED_QUIZ) - 1;
        if ($score < $pass) {
            json_out(['ok' => false, 'score' => $score, 'total' => count(TRUSTED_QUIZ),
                      'message' => 'قرّب! راجع التدريب تاني وجرب بكرة 💜']);
        }
        $el = trusted_eligibility($u);
        $auto = $el['ok'];
        q("insert into trusted_applications (user_id, quiz_score, status) values (?, ?, ?)
           on conflict (user_id) do update set quiz_score = excluded.quiz_score, status = excluded.status, created_at = now()",
          [$u['id'], $score, $auto ? 'approved' : 'pending']);
        if ($auto) q('update users set is_trusted = true where id = ?', [$u['id']]);
        json_out(['ok' => true, 'score' => $score, 'total' => count(TRUSTED_QUIZ), 'approved' => $auto,
                  'message' => $auto ? 'مبروك! بقيت ونيس موثوق 🎧' : 'نجحت في التدريب 🎉 طلبك عند الإدارة للمراجعة']);
    }],

    // المستخدم الجديد بيطلب ونيس موثوق يسمعه
    ['GET', '#^/listener/request$#', function () {
        $u = auth_user();
        json_out(q('select status, conversation_id, created_at from listener_requests where user_id = ?', [$u['id']])->fetch() ?: null);
    }],

    ['POST', '#^/listener/request$#', function () {
        $u = auth_user();
        if ($u['age_group'] === 'kids') fail(403, 'عشان أمانك، اتكلم في دواير الأطفال مع المشرف 💜');
        require_social($u);
        $note = clean_message(input_str('note', 300) ?: 'محتاج حد يسمعني');
        q("insert into listener_requests (user_id, age_group, note) values (?, ?, ?)
           on conflict (user_id) do update set note = excluded.note, status = 'open', conversation_id = null, created_at = now()",
          [$u['id'], $u['age_group'], $note]);
        $listeners = q("select id from users where is_trusted = true and age_group = ? and is_banned = false and id <> ?
                        and last_seen > now() - interval '1 day' limit 20", [$u['age_group'], $u['id']])->fetchAll(PDO::FETCH_COLUMN);
        foreach ($listeners as $lid) push_to_user((int)$lid, '🎧 حد جديد محتاجك', 'في حد لسه داخل ونس ومحتاج حد يسمعه', ['type' => 'listener_request']);
        json_out(['ok' => true], 201);
    }],

    ['DELETE', '#^/listener/request$#', function () {
        $u = auth_user();
        q('delete from listener_requests where user_id = ?', [$u['id']]);
        json_out(['ok' => true]);
    }],

    ['GET', '#^/listener/requests$#', function () {
        $u = auth_user();
        if (!db_bool($u['is_trusted']) && !is_staff($u)) fail(403, 'دي للونيس الموثوق بس');
        json_out(q(
            "select r.user_id, r.note, r.created_at, u.nickname, u.avatar, u.avatar_color,
                    (select string_agg(rs.icon || ' ' || rs.title_ar, ' • ') from user_reasons ur join reasons rs on rs.id = ur.reason_id where ur.user_id = r.user_id) as reasons
             from listener_requests r join users u on u.id = r.user_id
             where r.status = 'open' and r.age_group = ? and r.user_id <> ? and u.is_banned = false
               and not exists (select 1 from blocks b where (b.blocker_id = ? and b.blocked_id = r.user_id) or (b.blocker_id = r.user_id and b.blocked_id = ?))
             order by r.created_at limit 30",
            [$u['age_group'], $u['id'], $u['id'], $u['id']]
        )->fetchAll());
    }],

    ['POST', '#^/listener/requests/(\d+)/accept$#', function ($p) {
        $u = auth_user();
        if (!db_bool($u['is_trusted'])) fail(403, 'دي للونيس الموثوق بس');
        $pdo = db();
        $pdo->beginTransaction();
        $r = q("select user_id, age_group from listener_requests where user_id = ? and status = 'open' for update", [$p[1]])->fetch();
        if (!$r || $r['age_group'] !== $u['age_group']) {
            $pdo->rollBack();
            fail(409, 'حد تاني سبقك وبيسمعه دلوقتي 💜');
        }
        $convId = open_conversation((int)$u['id'], (int)$r['user_id'], 'listener');
        q("update listener_requests set status = 'accepted', conversation_id = ? where user_id = ?", [$convId, $r['user_id']]);
        $pdo->commit();
        push_to_user((int)$r['user_id'], '🎧 لقينالك ونيس موثوق', 'في حد مستعد يسمعك دلوقتي', ['type' => 'conversation', 'conversation_id' => $convId]);
        json_out(['conversation_id' => $convId]);
    }],

    // =====================================================================
    //  3) ساعات المراقبة الليلية
    // =====================================================================
    ['GET', '#^/duty$#', function () {
        $u = auth_user();
        json_out(night_info($u));
    }],

    ['POST', '#^/duty$#', function () {
        $u = auth_user();
        if (!is_staff($u) && !db_bool($u['is_trusted']) && $u['role'] !== 'doctor') fail(403, 'المناوبة للمشرفين والمتطوعين بس');
        if ($u['age_group'] !== 'adults') fail(403, 'المناوبة للكبار بس');
        $hours = input_int('hours', 2, 1, 8);
        q('update users set on_duty_until = now() + make_interval(hours => ?) where id = ?', [$hours, $u['id']]);
        json_out(['ok' => true, 'hours' => $hours]);
    }],

    ['DELETE', '#^/duty$#', function () {
        $u = auth_user();
        q('update users set on_duty_until = null where id = ?', [$u['id']]);
        json_out(['ok' => true]);
    }],

    ['POST', '#^/duty/talk$#', function () {
        $u = auth_user();
        if ($u['age_group'] === 'kids') fail(403, 'كلم بابا أو ماما أو خط نجدة الطفل 16000 💜');
        require_social($u);
        throttle('duty:' . $u['id'], 6, 3600);
        $v = q(
            "select o.id from users o
             where o.on_duty_until > now() and o.is_banned = false and o.id <> ? and o.age_group = ?
               and not exists (select 1 from blocks b where (b.blocker_id = ? and b.blocked_id = o.id) or (b.blocker_id = o.id and b.blocked_id = ?))
             order by (select count(*) from conversations c where c.kind = 'duty' and (c.user_a = o.id or c.user_b = o.id)
                         and c.created_at > now() - interval '3 hours'), random()
             limit 1",
            [$u['id'], $u['age_group'], $u['id'], $u['id']]
        )->fetchColumn();
        if (!$v) fail(404, 'مفيش حد مناوب دلوقتي 💜 لو محتاج مساعدة فورية كلم خط المساعدة');
        $convId = open_conversation((int)$u['id'], (int)$v, 'duty');
        push_to_user((int)$v, '🌙 حد محتاجك في المناوبة', 'في حد عايز يتكلم دلوقتي', ['type' => 'conversation', 'conversation_id' => $convId]);
        json_out(['conversation_id' => $convId]);
    }],

    // =====================================================================
    //  4) الشراكات
    // =====================================================================
    ['GET', '#^/partners$#', function () {
        $u = auth_user();
        $kind = input_str('kind', 20);
        json_out(q(
            "select id, kind, name, city, description, perk, code, url from partners
             where active = true and (? = '' or kind = ?) and (adults_only = false or ?::boolean)
             order by kind, name",
            [$kind, $kind, $u['age_group'] === 'adults' ? 'true' : 'false']
        )->fetchAll());
    }],

    // =====================================================================
    //  4) ونس+ والتبرع (الدعم الأساسي ببلاش دايماً)
    // =====================================================================
    ['GET', '#^/plus$#', function () {
        $u = auth_user();
        json_out([
            'is_plus'      => is_plus($u),
            'plus_until'   => $u['plus_until'],
            'price'        => (int)env('PLUS_PRICE', '50'),
            'instructions' => env('PLUS_PAYMENT_INSTRUCTIONS', 'حوّل المبلغ على InstaPay أو فودافون كاش، واكتب رقم العملية هنا. الإدارة هتفعّل اشتراكك خلال 24 ساعة.'),
            'avatars'      => PLUS_AVATARS,
            'requests'     => q('select id, kind, amount, status, created_at from plus_requests where user_id = ? order by id desc limit 10', [$u['id']])->fetchAll(),
        ]);
    }],

    ['POST', '#^/plus/requests$#', function () {
        $u = auth_user();
        if ($u['age_group'] !== 'adults') fail(403, 'الاشتراك والتبرع للكبار بس');
        throttle('plus:' . $u['id'], 5, 86400);
        $kind = input_str('kind', 10);
        if (!in_array($kind, ['plus', 'donation'], true)) fail(422, 'اختار اشتراك أو تبرع');
        $ref = input_str('payment_ref', 60);
        if (mb_strlen($ref) < 4) fail(422, 'اكتب رقم العملية');
        $amount = input_int('amount', 0, 0, 100000);
        q('insert into plus_requests (user_id, kind, amount, payment_ref) values (?, ?, ?, ?)', [$u['id'], $kind, $amount, $ref]);
        json_out(['ok' => true], 201);
    }],

    // =====================================================================
    //  لوحة الإدارة: مراجعة + تحليلات مجمعة من غير هوية
    // =====================================================================
    ['GET', '#^/staff/queue$#', function () {
        $u = auth_user();
        if (!is_staff($u)) fail(403, 'للإدارة بس');
        json_out([
            'stories' => q("select s.id, s.title, s.body, s.age_group, s.created_at from stories s where s.status = 'pending' order by s.id limit 50")->fetchAll(),
            'photos'  => q("select e.id, e.body, e.age_group, e.created_at from weekly_entries e where e.status = 'pending' order by e.id limit 50")->fetchAll(),
            'trusted' => q("select a.user_id, a.quiz_score, a.created_at, u.nickname, u.age_group, u.created_at as joined_at,
                                   (select count(*) from thanks t where t.to_user = u.id) as thanks,
                                   (select count(*) from reports r where r.reported_user_id = u.id) as reports
                            from trusted_applications a join users u on u.id = a.user_id where a.status = 'pending' order by a.created_at")->fetchAll(),
            'plus'    => $u['role'] === 'admin'
                ? q("select p.id, p.kind, p.amount, p.payment_ref, p.created_at, u.nickname from plus_requests p join users u on u.id = p.user_id where p.status = 'pending' order by p.id")->fetchAll()
                : [],
        ]);
    }],

    ['POST', '#^/staff/(stories|photos|trusted|plus)/(\d+)$#', function ($p) {
        $u = auth_user();
        if (!is_staff($u)) fail(403, 'للإدارة بس');
        $approve = input_str('action', 10) === 'approve';
        $id = (int)$p[2];
        switch ($p[1]) {
            case 'stories':
                q('update stories set status = ?, reviewed_by = ?, reviewed_at = now() where id = ?', [$approve ? 'approved' : 'rejected', $u['id'], $id]);
                $owner = q('select user_id from stories where id = ?', [$id])->fetchColumn();
                if ($owner && $approve) push_to_user((int)$owner, '🌱 قصتك اتنشرت', 'قصتك هتفرق مع ناس كتير. شكراً إنك شاركتها', ['type' => 'story']);
                break;
            case 'photos':
                q('update weekly_entries set status = ? where id = ?', [$approve ? 'visible' : 'hidden', $id]);
                break;
            case 'trusted':
                q('update trusted_applications set status = ?, reviewed_by = ? where user_id = ?', [$approve ? 'approved' : 'rejected', $u['id'], $id]);
                q('update users set is_trusted = ? where id = ?', [$approve ? 'true' : 'false', $id]);
                if ($approve) push_to_user($id, '🎧 بقيت ونيس موثوق', 'شكراً إنك هنا عشان الناس الجديدة', ['type' => 'trusted']);
                break;
            case 'plus':
                require_role($u, 'admin');
                $r = q('select user_id, kind from plus_requests where id = ?', [$id])->fetch();
                if (!$r) fail(404, 'الطلب مش موجود');
                q('update plus_requests set status = ?, reviewed_by = ? where id = ?', [$approve ? 'approved' : 'rejected', $u['id'], $id]);
                if ($approve && $r['kind'] === 'plus') {
                    q("update users set is_plus = true,
                       plus_until = greatest(coalesce(plus_until, now()), now()) + make_interval(days => ?) where id = ?",
                      [(int)env('PLUS_DAYS', '30'), $r['user_id']]);
                    push_to_user((int)$r['user_id'], '✨ ونس+ اتفعّل', 'شكراً إنك بتدعم ونس 💜', ['type' => 'plus']);
                }
                break;
        }
        json_out(['ok' => true]);
    }],

    ['GET', '#^/staff/analytics$#', function () {
        $u = auth_user();
        require_role($u, 'admin');
        $days = input_int('days', 30, 7, 365);
        $tz = app_tz()->getName();

        $reasons = q("select r.icon || ' ' || r.title_ar as label, count(*) as n
                      from user_reasons ur join reasons r on r.id = ur.reason_id join users u on u.id = ur.user_id
                      where u.is_banned = false group by r.id order by n desc")->fetchAll();

        $hours = array_fill(0, 24, 0);
        foreach (q("select extract(hour from created_at at time zone ?)::int as h, count(*) as n from (
                      select created_at from messages where created_at > now() - make_interval(days => ?)
                      union all select created_at from room_messages where created_at > now() - make_interval(days => ?)
                    ) x group by h", [$tz, $days, $days])->fetchAll() as $r) $hours[(int)$r['h']] = (int)$r['n'];

        $lonely = array_fill(0, 24, 0);
        foreach (q("select extract(hour from created_at at time zone ?)::int as h, count(*) as n from moods
                    where mood <= 2 and created_at > now() - make_interval(days => ?) group by h", [$tz, $days])->fetchAll() as $r) {
            $lonely[(int)$r['h']] = (int)$r['n'];
        }

        $moodDist = array_fill(1, 5, 0);
        foreach (q("select mood, count(*) as n from moods where created_at > now() - make_interval(days => ?) group by mood", [$days])->fetchAll() as $r) {
            $moodDist[(int)$r['mood']] = (int)$r['n'];
        }

        $ages = q('select age_group as label, count(*) as n from users where is_banned = false group by age_group order by n desc')->fetchAll();
        $dialects = q('select dialect as label, count(*) as n from users where is_banned = false group by dialect order by n desc')->fetchAll();
        $assess = q("select kind || ':' || level as label, count(*) as n from assessments where created_at > now() - make_interval(days => ?) group by kind, level order by kind, n desc", [$days])->fetchAll();

        $usage = q("select
              (select count(*) from users where created_at > now() - make_interval(days => ?)) as new_users,
              (select count(distinct user_id) from moods where created_at > now() - make_interval(days => ?)) as active_mood_users,
              (select count(*) from metoo_posts where created_at > now() - make_interval(days => ?)) as metoo_posts,
              (select count(*) from metoo_reactions where created_at > now() - make_interval(days => ?)) as metoo_reactions,
              (select count(*) from kind_letters where created_at > now() - make_interval(days => ?)) as kind_letters,
              (select count(*) from kind_letters where felt_at > now() - make_interval(days => ?)) as kind_letters_felt,
              (select count(*) from future_letters where created_at > now() - make_interval(days => ?)) as future_letters,
              (select count(*) from stories where status = 'approved') as stories,
              (select count(*) from weekly_entries where created_at > now() - make_interval(days => ?)) as weekly_entries,
              (select count(*) from conversations where kind = 'listener' and created_at > now() - make_interval(days => ?)) as listener_chats,
              (select count(*) from conversations where kind = 'duty' and created_at > now() - make_interval(days => ?)) as duty_chats,
              (select count(*) from users where is_trusted) as trusted_listeners",
            array_fill(0, 10, $days))->fetch();

        // بيانات مجمعة بس — أي رقم أقل من K_ANON بيتخفي عشان محدش يتعرف
        json_out([
            'days'        => $days,
            'k'           => K_ANON,
            'reasons'     => kanon_rows($reasons),
            'hours'       => array_map('kanon', $hours),
            'lonely_hours'=> array_map('kanon', $lonely),
            'moods'       => array_map('kanon', array_values($moodDist)),
            'age_groups'  => kanon_rows($ages),
            'dialects'    => kanon_rows($dialects),
            'assessments' => kanon_rows($assess),
            'usage'       => array_map(fn($v) => kanon((int)$v), $usage),
        ]);
    }],
];

// =====================================================================
//  Guards — بتتنادى من index.php قبل الـ routes الأساسية
// =====================================================================
function wanas2_guards(string $method, string $path): void
{
    if ($method !== 'POST') return;

    // فترة تهدئة للجداد: مفيش رسايل خاصة لحد ما يتفاعلوا في الدواير
    if ($path === '/match') {
        $u = auth_user();
        $cd = cooldown_info($u);
        if ($cd['active']) fail(403, $cd['message'], 'cooldown');
        return;
    }
    if (preg_match('#^/conversations/(\d+)/(messages|voice)$#', $path, $m)) {
        $u = auth_user();
        $c = q('select kind, is_doctor from conversations where id = ? and (user_a = ? or user_b = ?)', [$m[1], $u['id'], $u['id']])->fetch();
        if ($c && $c['kind'] === 'match' && !db_bool($c['is_doctor'])) {
            $cd = cooldown_info($u);
            if ($cd['active']) fail(403, $cd['message'], 'cooldown');
        }
        return;
    }
    // ساعة ونس: الدايرة مفتوحة في ميعادها بس
    if (preg_match('#^/rooms/(\d+)/messages$#', $path, $m)) {
        $kind = q('select kind from rooms where id = ?', [$m[1]])->fetchColumn();
        if ($kind === 'hour') {
            $u = auth_user();
            $h = wanas_hour($u);
            if (!$h['open'] && !is_staff($u)) fail(423, 'ساعة ونس بتفتح الساعة ' . $h['label'] . ' كل يوم 🕙 مستنيينك', 'hour_closed');
        }
    }
}

// =====================================================================
//  Helpers
// =====================================================================
function app_tz(): DateTimeZone
{
    static $tz = null;
    return $tz ??= new DateTimeZone(env('APP_TZ', 'Africa/Cairo'));
}

function local_now(): DateTime
{
    return new DateTime('now', app_tz());
}

function is_plus(array $u): bool
{
    return db_bool($u['is_plus']) && (!$u['plus_until'] || strtotime($u['plus_until']) > time());
}

function user_prefs(array $u): array
{
    return [
        'dialect'    => $u['dialect'],
        'is_plus'    => is_plus($u),
        'plus_until' => $u['plus_until'],
        'is_trusted' => db_bool($u['is_trusted']),
        'on_duty'    => $u['on_duty_until'] && strtotime($u['on_duty_until']) > time(),
        'created_at' => $u['created_at'],
        'cooldown'   => cooldown_info($u),
    ];
}

/** أول 48 ساعة: لازم 3 رسايل في الدواير قبل الرسايل الخاصة (بيقلل الحسابات المزعجة) */
function cooldown_info(array $u): array
{
    $hours = (int)env('NEW_USER_COOLDOWN_HOURS', '48');
    $need = (int)env('NEW_USER_MIN_ROOM_MESSAGES', '3');
    $ageH = (time() - strtotime($u['created_at'])) / 3600;
    if ($ageH >= $hours || is_staff($u) || $u['role'] === 'doctor') return ['active' => false];
    $done = (int)q('select count(*) from room_messages where user_id = ?', [$u['id']])->fetchColumn();
    if ($done >= $need) return ['active' => false];
    $left = $need - $done;
    return [
        'active'      => true,
        'room_needed' => $left,
        'ends_at'     => date(DATE_ATOM, strtotime($u['created_at']) + $hours * 3600),
        'message'     => "أهلاً بيك في ونس 🌱 أول يومين اتعرّف على الناس في الدواير الأول: فاضلك $left رسالة في أي دايرة وبعدها تقدر تكلم حد لوحده. ولو محتاج حد يسمعك دلوقتي، اطلب \"ونيس موثوق\".",
    ];
}

function wanas_hour(array $u): array
{
    $startH = (int)env('WANAS_HOUR', '22');
    $len = (int)env('WANAS_HOUR_MINUTES', '60');
    $now = local_now();
    $start = (clone $now)->setTime($startH, 0);
    $end = (clone $start)->modify("+$len minutes");
    if ($now >= $end) {
        $start->modify('+1 day');
        $end->modify('+1 day');
    }
    $open = $now >= $start && $now < $end;
    $room = q("select id, title from rooms where kind = 'hour' and age_group = ? limit 1", [$u['age_group']])->fetch();
    $active = $room ? (int)q("select count(distinct user_id) from room_messages where room_id = ? and created_at > now() - interval '15 minutes'", [$room['id']])->fetchColumn() : 0;
    $h12 = $startH % 12 ?: 12;
    return [
        'open'       => $open,
        'starts_at'  => $start->format(DATE_ATOM),
        'ends_at'    => $end->format(DATE_ATOM),
        'label'      => $h12 . ($startH < 12 ? ' الصبح' : ' بالليل'),
        'room_id'    => $room ? (int)$room['id'] : null,
        'title'      => $room['title'] ?? '🕙 ساعة ونس',
        'active_now' => $active,
    ];
}

function night_info(array $u): array
{
    $from = (int)env('NIGHT_START', '23');
    $to = (int)env('NIGHT_END', '6');
    $h = (int)local_now()->format('G');
    $isNight = $from > $to ? ($h >= $from || $h < $to) : ($h >= $from && $h < $to);
    $count = (int)q('select count(*) from users where on_duty_until > now() and is_banned = false and age_group = ?', [$u['age_group']])->fetchColumn();
    return [
        'is_night' => $isNight,
        'on_duty'  => $u['age_group'] === 'kids' ? 0 : $count,
        'me_on_duty' => $u['on_duty_until'] && strtotime($u['on_duty_until']) > time(),
        'can_talk' => $u['age_group'] !== 'kids' && $count > 0,
    ];
}

/** بتوصّل رسالة لطيفة لحد مزاجه وحش (آخر 24 ساعة) ومخدش رسالة من 12 ساعة */
function deliver_kind_letter(array $u): void
{
    $low = q("select 1 from moods where user_id = ? and mood <= 2 and created_at > now() - interval '24 hours' limit 1", [$u['id']])->fetchColumn();
    if (!$low) return;
    $recent = q("select 1 from kind_letters where recipient_id = ? and delivered_at > now() - interval '12 hours' limit 1", [$u['id']])->fetchColumn();
    if ($recent) return;
    $id = q(
        "update kind_letters set recipient_id = ?, delivered_at = now()
         where id = (
           select l.id from kind_letters l join users s on s.id = l.sender_id
           where l.recipient_id is null and l.hidden = false and l.age_group = ? and l.sender_id <> ? and s.is_banned = false
             and not exists (select 1 from blocks b where (b.blocker_id = ? and b.blocked_id = l.sender_id) or (b.blocker_id = l.sender_id and b.blocked_id = ?))
           order by l.id limit 1 for update of l skip locked)
         returning id",
        [$u['id'], $u['age_group'], $u['id'], $u['id'], $u['id']]
    )->fetchColumn();
    if ($id) push_to_user((int)$u['id'], '💌 وصلتلك رسالة', 'حد غريب كتبلك كلمة حلوة النهارده', ['type' => 'kind_letter']);
}

function current_weekly(): ?array
{
    $count = (int)q('select count(*) from weekly_challenges')->fetchColumn();
    if (!$count) return null;
    $monday = (new DateTime('monday this week', app_tz()))->setTime(0, 0);
    $week = intdiv($monday->getTimestamp(), 7 * 86400);
    $c = q('select id, prompt, icon from weekly_challenges order by id offset ? limit 1', [$week % $count])->fetch();
    if (!$c) return null;
    $c['week_start'] = $monday->format('Y-m-d');
    $c['ends_at'] = (clone $monday)->modify('+7 days')->format(DATE_ATOM);
    return $c;
}

function upload_dir(): string
{
    $dir = env('UPLOAD_DIR') ?: dirname(__DIR__) . '/storage/uploads';
    if (!is_dir($dir)) @mkdir($dir, 0700, true);
    return $dir;
}

/** بنعيد حفظ الصورة بـ GD: ده بيمسح أي EXIF (زي مكان التصوير GPS) */
function save_photo(array $f): string
{
    if ($f['error'] !== UPLOAD_ERR_OK || !is_uploaded_file($f['tmp_name'])) fail(422, 'الصورة ما اترفعتش، جرب تاني');
    if ($f['size'] > 6 * 1024 * 1024) fail(422, 'الصورة كبيرة أوي (الحد 6 ميجا)');
    $info = @getimagesize($f['tmp_name']);
    if (!$info || !in_array($info[2], [IMAGETYPE_JPEG, IMAGETYPE_PNG, IMAGETYPE_WEBP], true)) fail(422, 'لازم الصورة تكون JPG أو PNG');
    if (!function_exists('imagecreatefromstring')) fail(503, 'رفع الصور مش متاح دلوقتي');
    $img = @imagecreatefromstring((string)file_get_contents($f['tmp_name']));
    if (!$img) fail(422, 'الصورة مش سليمة');
    $w = imagesx($img); $h = imagesy($img);
    $scale = min(1, 1280 / max($w, $h));
    $nw = (int)round($w * $scale); $nh = (int)round($h * $scale);
    $out = imagecreatetruecolor($nw, $nh);
    imagefill($out, 0, 0, imagecolorallocate($out, 255, 255, 255));
    imagecopyresampled($out, $img, 0, 0, 0, 0, $nw, $nh, $w, $h);
    $name = bin2hex(random_bytes(16)) . '.jpg';
    imagejpeg($out, upload_dir() . '/' . $name, 82);
    return $name;
}

/** UCLA-3 (Hughes et al. 2004) و GAD-7 (Spitzer et al. 2006) */
function score_assessment(string $kind, array $a): array
{
    if ($kind === 'ucla3') {
        if (count($a) !== 3) fail(422, 'جاوب على الـ 3 أسئلة');
        foreach ($a as $v) if ($v < 1 || $v > 3) fail(422, 'إجابة غلط');
        $score = array_sum($a);   // 3..9
        $level = $score >= 6 ? 'high' : ($score >= 5 ? 'moderate' : 'low');
        $msg = [
            'low'      => 'إحساسك بالوحدة قليل دلوقتي. حافظ على الناس اللي بتونسك 💜',
            'moderate' => 'في إحساس بالوحدة موجود. خطوة صغيرة زي دايرة أو رسالة لحد ممكن تفرق.',
            'high'     => 'إحساسك بالوحدة عالي، وده مش ذنبك. ونس هنا معاك، ولو الإحساس ده طوّل يستاهل تكلم متخصص.',
        ][$level];
        return ['kind' => $kind, 'score' => $score, 'max' => 9, 'level' => $level, 'message' => $msg, 'suggest_doctor' => $level === 'high'];
    }
    if ($kind === 'gad7') {
        if (count($a) !== 7) fail(422, 'جاوب على الـ 7 أسئلة');
        foreach ($a as $v) if ($v < 0 || $v > 3) fail(422, 'إجابة غلط');
        $score = array_sum($a);   // 0..21
        $level = $score >= 15 ? 'severe' : ($score >= 10 ? 'moderate' : ($score >= 5 ? 'mild' : 'minimal'));
        $msg = [
            'minimal'  => 'القلق عندك في الطبيعي. كمّل على اللي بتعمله 🌿',
            'mild'     => 'في قلق خفيف. تمرين التنفس والأصوات الهادية ممكن يساعدوك.',
            'moderate' => 'القلق عندك متوسط. يستاهل تتكلم مع متخصص يساعدك تفهمه.',
            'severe'   => 'القلق عندك عالي. ننصحك جداً تكلم دكتور نفسي، إنت تستاهل ترتاح 💜',
        ][$level];
        return ['kind' => $kind, 'score' => $score, 'max' => 21, 'level' => $level, 'message' => $msg, 'suggest_doctor' => $score >= 10];
    }
    fail(422, 'الاختبار ده مش موجود');
}

const TRUSTED_QUIZ = [
    ['q' => 'حد كتبلك "أنا تعبان ومحدش فاهمني". أحسن رد؟',
     'options' => ['متكبرش الموضوع، كلنا كده', 'أنا هنا وسامعك… تحب تحكيلي حصل إيه؟', 'روح لدكتور'], 'answer' => 1],
    ['q' => 'حد طلب رقمك عشان تتكلموا واتساب. تعمل إيه؟',
     'options' => ['أديله الرقم عادي', 'أرفض بلطف وأفضل في ونس، ولو أصر أبلّغ', 'أديله حسابي على إنستجرام'], 'answer' => 1],
    ['q' => 'حد قال إنه بيفكر يأذي نفسه. أول حاجة؟',
     'options' => ['أغير الموضوع عشان ميزعلش', 'أطمنه إنه مش لوحده وأوريه أرقام المساعدة 🆘 فوراً', 'أقوله إنه بيبالغ'], 'answer' => 1],
    ['q' => 'إيه أهم حاجة في الاستماع؟',
     'options' => ['أدي نصايح كتير بسرعة', 'أحكي عن مشاكلي أنا', 'أسمع من غير حكم وأسأل أسئلة مفتوحة'], 'answer' => 2],
    ['q' => 'حسيت إن الكلام تقيل عليك ومش قادر تكمل. تعمل إيه؟',
     'options' => ['أكمل غصب عني', 'أقوله بلطف إني محتاج أرتاح، وأوجهه لدايرة أو متخصص', 'أقفل من غير ما أقول حاجة'], 'answer' => 1],
];

/** 30 يوم في ونس + 3 شكر على الأقل + مفيش بلاغات في 90 يوم + مش طفل */
function trusted_eligibility(array $u): array
{
    $days = (int)floor((time() - strtotime($u['created_at'])) / 86400);
    $thanks = thanks_count((int)$u['id']);
    $reports = (int)q("select count(*) from reports where reported_user_id = ? and created_at > now() - interval '90 days'", [$u['id']])->fetchColumn();
    $notKid = $u['age_group'] !== 'kids';
    return [
        'ok'          => $notKid && $days >= 30 && $thanks >= 3 && $reports === 0,
        'not_kid'     => $notKid,
        'days'        => $days, 'days_needed' => 30,
        'thanks'      => $thanks, 'thanks_needed' => 3,
        'reports'     => $reports,
    ];
}

function open_conversation(int $me, int $other, string $kind): int
{
    $a = min($me, $other);
    $b = max($me, $other);
    $id = q('select id from conversations where user_a = ? and user_b = ?', [$a, $b])->fetchColumn();
    if ($id) return (int)$id;
    return (int)q('insert into conversations (user_a, user_b, kind) values (?, ?, ?) returning id', [$a, $b, $kind])->fetchColumn();
}

function kanon(int $n): ?int
{
    return $n > 0 && $n < K_ANON ? null : $n;
}

function kanon_rows(array $rows): array
{
    return array_map(fn($r) => ['label' => $r['label'], 'n' => kanon((int)$r['n'])], $rows);
}
