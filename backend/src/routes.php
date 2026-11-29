<?php
declare(strict_types=1);

/**
 * كل الـ endpoints بتاعة ونس.
 * الشكل: [METHOD, regex, handler(array $params)]
 */

const AVATARS = ['🌙', '⭐', '🌿', '🌸', '🌊', '☁️', '🕊️', '🦋', '🌻', '🍃', '🔥', '❄️'];
const COLORS  = ['#6556A8', '#F3A995', '#A9C7B5', '#8E7CC3', '#E8A87C', '#7FB3A0'];

return array_merge([

    // ================= Auth =================
    // 19) Captcha للفورمز (تسجيل / دخول / خروجة)
    ['GET', '#^/captcha$#', function () {
        throttle('captcha:' . client_ip(), 40, 600);
        json_out(captcha_create());
    }],

    ['POST', '#^/auth/register$#', function () {
        throttle('register:' . client_ip(), 5, 3600);   // 16) حد أقصى 5 حسابات في الساعة لكل IP
        verify_captcha();                                // 19)

        $nickname  = input_str('nickname', 40);
        $password  = is_string(input('password')) ? input('password') : '';
        $birthYear = input_int('birth_year');
        $reasonIds = input_ids('reason_ids', 5);

        if (mb_strlen($nickname) < 3 || mb_strlen($nickname) > 20) fail(422, 'الاسم المستعار لازم يكون من 3 لـ 20 حرف');
        if (!preg_match('/^[\p{Arabic}\p{L}\p{N}_ ]+$/u', $nickname)) fail(422, 'الاسم المستعار فيه رموز مش مسموحة');
        if ($problem = password_problem($password, $nickname)) fail(422, $problem, 'weak_password');   // 17)
        $ageGroup = age_group_for($birthYear);

        if (q('select 1 from users where lower(nickname) = lower(?)', [$nickname])->fetchColumn()) {
            fail(409, 'الاسم ده مستخدم، جرب اسم تاني');
        }

        // الأطفال: الحساب بيستنى موافقة ولي الأمر قبل أي كلام مع حد
        $isKid = $ageGroup === 'kids';
        $id = (int)q(
            'insert into users (nickname, password_hash, birth_year, age_group, avatar, avatar_color, parent_consent, consent_code)
             values (?, ?, ?, ?, ?, ?, ?, ?) returning id',
            [$nickname, hash_password($password), $birthYear, $ageGroup,   // 18) Argon2id
             AVATARS[array_rand(AVATARS)], COLORS[array_rand(COLORS)],
             $isKid ? 'false' : 'true', $isKid ? bin2hex(random_bytes(4)) : null]
        )->fetchColumn();

        foreach ($reasonIds as $rid) {
            q('insert into user_reasons (user_id, reason_id) select ?, id from reasons where id = ? on conflict do nothing', [$id, $rid]);
        }

        app_log('info', 'user_registered', ['user_id' => $id]);
        json_out(['token' => issue_token($id)], 201);
    }],

    ['POST', '#^/auth/login$#', function () {
        // الخانة دي بتقبل الاسم المستعار، أو الإيميل (الإيميل موجود لحسابات الإدارة بس)
        $nickname = input_str('nickname', 120);
        $byEmail  = str_contains($nickname, '@');
        if (!$byEmail) $nickname = mb_substr($nickname, 0, 40);
        $password = is_string(input('password')) ? input('password') : '';
        if ($nickname === '' || $password === '' || mb_strlen($password) > 128) fail(422, 'اكتب الاسم وكلمة السر');

        // 16) Rate limiting على المحاولات الغلط (كل 15 دقيقة):
        //     5 لكل (IP + اسم) — 20 لكل IP — 30 لكل اسم
        $nickKey = mb_strtolower($nickname);
        $keys = [
            ['login:ipnick:' . client_ip() . '|' . $nickKey, 5],
            ['login:ip:' . client_ip(), 20],
            ['login:nick:' . $nickKey, 30],
        ];
        foreach ($keys as [$k, $max]) throttle_check($k, $max, 900);

        verify_captcha();   // 19)

        $u = q('select id, password_hash, is_banned from users where ' . ($byEmail ? 'lower(email)' : 'lower(nickname)') . ' = lower(?)',
               [$nickname])->fetch();
        // بنعمل verify حتى لو الاسم مش موجود، عشان وقت الرد ما يكشفش الأسماء الموجودة
        $ok = check_password($password, $u['password_hash'] ?? DUMMY_PASSWORD_HASH);
        if (!$u || !$ok) {
            foreach ($keys as [$k]) throttle_hit($k);
            app_log('notice', 'login_failed');
            fail(401, 'الاسم أو كلمة السر غلط');
        }
        if (db_bool($u['is_banned'])) fail(403, 'الحساب ده موقوف');

        throttle_clear($keys[0][0]);
        // 18) ترقية أي hash قديم (bcrypt) لـ Argon2id أوتوماتيك
        if (!str_starts_with($u['password_hash'], '$argon2') || password_needs_rehash($u['password_hash'], password_algo(), password_opts())) {
            q('update users set password_hash = ? where id = ?', [hash_password($password), $u['id']]);
        }
        json_out(['token' => issue_token((int)$u['id'])]);
    }],

    ['POST', '#^/auth/logout$#', function () {
        auth_user();
        $h = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '';
        if (preg_match('/^Bearer\s+([a-f0-9]{64})$/i', $h, $m)) {
            q('delete from sessions where token_hash = ?', [hash('sha256', $m[1])]);
        }
        json_out(['ok' => true]);
    }],

    // ================= Profile =================
    ['GET', '#^/me$#', function () {
        $u = auth_user();
        $reasons = q('select r.id, r.key, r.title_ar, r.icon from user_reasons ur join reasons r on r.id = ur.reason_id where ur.user_id = ?', [$u['id']])->fetchAll();
        $thanks = thanks_count((int)$u['id']);
        $needsConsent = $u['age_group'] === 'kids' && !db_bool($u['parent_consent']);
        json_out(public_user($u) + [
            'age_group'      => $u['age_group'],
            'bio'            => $u['bio'],
            'reasons'        => $reasons,
            'parent_consent' => !$needsConsent,
            'consent_url'    => $needsConsent ? public_url() . '/consent/' . $u['consent_code'] : null,
            'consent_code'   => $needsConsent ? $u['consent_code'] : null,
            'thanks_count'   => $thanks,
            'badge'          => badge_for($thanks),
        ]);
    }],

    ['PUT', '#^/me$#', function () {
        $u = auth_user();
        $avatar = input_str('avatar', 8, false, (string)$u['avatar']);
        $bio    = input('bio') === null ? (string)$u['bio'] : input_str('bio', 200, true);
        if (!in_array($avatar, AVATARS, true)) $avatar = $u['avatar'];
        q('update users set avatar = ?, bio = ? where id = ?', [$avatar, $bio, $u['id']]);

        if (is_array(input('reason_ids'))) {
            q('delete from user_reasons where user_id = ?', [$u['id']]);
            foreach (input_ids('reason_ids', 5) as $rid) {
                q('insert into user_reasons (user_id, reason_id) select ?, id from reasons where id = ? on conflict do nothing', [$u['id'], $rid]);
            }
        }
        json_out(['ok' => true]);
    }],

    ['DELETE', '#^/me$#', function () {
        // حق المستخدم يمسح كل حاجة عنه
        $u = auth_user();
        $files = q(
            'select m.media_path from messages m join conversations c on c.id = m.conversation_id
             where (c.user_a = ? or c.user_b = ?) and m.media_path is not null',
            [$u['id'], $u['id']]
        )->fetchAll(PDO::FETCH_COLUMN);
        q('delete from users where id = ?', [$u['id']]);
        foreach ($files as $f) @unlink(voice_dir() . '/' . basename($f));
        json_out(['ok' => true]);
    }],

    ['GET', '#^/meta/avatars$#', fn() => json_out(AVATARS)],

    // ================= Reasons & Quotes =================
    ['GET', '#^/reasons$#', fn() => json_out(q('select id, key, title_ar, icon from reasons order by id')->fetchAll())],

    ['GET', '#^/quotes$#', function () {
        $cat = input_str('category', 30);
        if ($cat !== '' && !preg_match('/^[a-z_]+$/', $cat)) fail(422, 'تصنيف غلط');
        $rows = $cat !== ''
            ? q('select id, body, author, category from quotes where category = ? order by id', [$cat])->fetchAll()
            : q('select id, body, author, category from quotes order by id')->fetchAll();
        json_out($rows);
    }],

    ['GET', '#^/quotes/daily$#', function () {
        // نفس المقولة لكل الناس طول اليوم
        $count = (int)q("select count(*) from quotes where category <> 'decisions'")->fetchColumn();
        $offset = $count ? ((int)date('z') % $count) : 0;
        json_out(q("select id, body, author, category from quotes where category <> 'decisions' order by id offset ? limit 1", [$offset])->fetch() ?: null);
    }],

    // ================= Home stats =================
    ['GET', '#^/home$#', function () {
        $u = auth_user();
        $online = (int)q("select count(*) from users where last_seen > now() - interval '5 minutes'")->fetchColumn();
        $similar = (int)q(
            'select count(distinct ur2.user_id) from user_reasons ur1
             join user_reasons ur2 on ur2.reason_id = ur1.reason_id and ur2.user_id <> ur1.user_id
             join users u2 on u2.id = ur2.user_id and u2.age_group = ?
             where ur1.user_id = ?',
            [$u['age_group'], $u['id']]
        )->fetchColumn();
        $unread = (int)q(
            'select count(*) from messages m join conversations c on c.id = m.conversation_id
             where (c.user_a = ? or c.user_b = ?) and m.sender_id <> ? and m.read_at is null',
            [$u['id'], $u['id'], $u['id']]
        )->fetchColumn();
        $todayMood = q("select mood from moods where user_id = ? and created_at::date = current_date order by id desc limit 1", [$u['id']])->fetchColumn();
        json_out([
            'online_now'    => $online,
            'similar_people'=> $similar,
            'unread'        => $unread,
            'today_mood'    => $todayMood === false ? null : (int)$todayMood,
        ]);
    }],

    // ================= Mood =================
    ['POST', '#^/moods$#', function () {
        $u = auth_user();
        $mood = input_int('mood');
        if ($mood < 1 || $mood > 5) fail(422, 'اختار مزاجك من 1 لـ 5');
        q('insert into moods (user_id, mood, note) values (?, ?, ?)', [$u['id'], $mood, input_str('note', 300, true)]);
        json_out(['ok' => true], 201);
    }],

    ['GET', '#^/moods$#', function () {
        $u = auth_user();
        json_out(q("select mood, note, created_at from moods where user_id = ? and created_at > now() - interval '30 days' order by created_at", [$u['id']])->fetchAll());
    }],

    // ================= Rooms (دواير) =================
    ['GET', '#^/rooms$#', function () {
        $u = auth_user();
        $modOnline = moderator_online();
        $rows = q(
            "select r.id, r.reason_id, r.title, r.description, r.age_group, rs.icon,
               (select count(distinct rm.user_id) from room_messages rm where rm.room_id = r.id and rm.created_at > now() - interval '1 day') as active_today,
               exists(select 1 from user_reasons ur where ur.user_id = ? and ur.reason_id = r.reason_id) as is_mine
             from rooms r left join reasons rs on rs.id = r.reason_id
             where r.age_group = ? or (?::boolean and r.age_group = 'kids')
             order by (r.age_group = ?) desc, is_mine desc, r.id",
            [$u['id'], $u['age_group'], is_staff($u) ? 'true' : 'false', $u['age_group']]
        )->fetchAll();
        foreach ($rows as &$r) {
            $r['moderator_online'] = $r['age_group'] === 'kids' ? $modOnline : null;
            $r['locked'] = $r['age_group'] === 'kids' && kids_rooms_need_moderator() && !$modOnline;
        }
        json_out($rows);
    }],

    ['GET', '#^/rooms/(\d+)/messages$#', function ($p) {
        $u = auth_user();
        room_for($u, (int)$p[1]);
        $after = input_int('after', 0, 0);
        $rows = q(
            'select m.id, m.body, m.created_at, u.id as user_id, u.nickname, u.avatar, u.avatar_color, u.role,
                    (select count(*) from thanks t where t.to_user = u.id) as thanks_count
             from room_messages m join users u on u.id = m.user_id
             where m.room_id = ? and m.id > ?
               and not exists (select 1 from blocks b where b.blocker_id = ? and b.blocked_id = m.user_id)
             order by m.id desc limit 100',
            [$p[1], $after, $u['id']]
        )->fetchAll();
        foreach ($rows as &$r) $r['badge'] = badge_for((int)$r['thanks_count']);
        unset($r);
        json_out(array_reverse($rows));
    }],

    ['POST', '#^/rooms/(\d+)/messages$#', function ($p) {
        $u = auth_user();
        $room = room_for($u, (int)$p[1]);
        require_not_muted($u);
        if ($room['age_group'] === 'kids' && !is_staff($u) && kids_rooms_need_moderator() && !moderator_online()) {
            fail(423, 'الدايرة مقفولة دلوقتي لحد ما المشرف يرجع 🛡️ جرب بعد شوية');
        }
        throttle('msg:' . $u['id'], 30, 60);   // ضد الـ spam: 30 رسالة في الدقيقة
        $body = clean_message(is_string(input('body')) ? input('body') : '');
        $crisis = moderate_message($u, $body, 'room:' . $room['id']);
        $id = q('insert into room_messages (room_id, user_id, body) values (?, ?, ?) returning id', [$p[1], $u['id'], $body])->fetchColumn();
        json_out(['id' => (int)$id, 'crisis' => $crisis], 201);
    }],

    // ================= Matching (دوّرلي على حد) =================
    ['POST', '#^/match$#', function () {
        $u = auth_user();
        if ($u['age_group'] === 'kids') fail(403, 'عشان أمانك، الأطفال بيتكلموا في الدواير مع المشرف بس 💜');
        $pdo = db();
        $pdo->beginTransaction();

        // أفضل شخص مستني: نفس الفئة العمرية، أكتر أسباب مشتركة، مش محظور
        $other = q(
            "select mq.user_id,
                    (select count(*) from user_reasons a join user_reasons b on a.reason_id = b.reason_id
                     where a.user_id = ? and b.user_id = mq.user_id) as shared
             from match_queue mq join users o on o.id = mq.user_id
             where mq.user_id <> ? and o.age_group = ? and o.is_banned = false
               and o.last_seen > now() - interval '20 seconds'   -- لسه فاتح شاشة البحث
               and not exists (select 1 from blocks b where (b.blocker_id = ? and b.blocked_id = mq.user_id) or (b.blocker_id = mq.user_id and b.blocked_id = ?))
               and not exists (select 1 from conversations c where (c.user_a = least(?::bigint, mq.user_id) and c.user_b = greatest(?::bigint, mq.user_id)))
             order by shared desc, mq.created_at
             limit 1 for update of mq skip locked",
            [$u['id'], $u['id'], $u['age_group'], $u['id'], $u['id'], $u['id'], $u['id']]
        )->fetch();

        if (!$other) {
            q('insert into match_queue (user_id) values (?) on conflict (user_id) do nothing', [$u['id']]);
            $pdo->commit();

            // يمكن حد تاني لقاني وعمل محادثة جديدة
            $conv = q(
                "select id from conversations where (user_a = ? or user_b = ?) and is_doctor = false
                 and created_at > now() - interval '15 seconds' order by id desc limit 1",
                [$u['id'], $u['id']]
            )->fetchColumn();
            if ($conv) {
                q('delete from match_queue where user_id = ?', [$u['id']]);
                json_out(['matched' => true, 'conversation_id' => (int)$conv]);
            }
            json_out(['matched' => false]);
        }

        $a = min((int)$u['id'], (int)$other['user_id']);
        $b = max((int)$u['id'], (int)$other['user_id']);
        $convId = (int)q('insert into conversations (user_a, user_b) values (?, ?) returning id', [$a, $b])->fetchColumn();
        q('delete from match_queue where user_id in (?, ?)', [$u['id'], $other['user_id']]);
        $pdo->commit();
        push_to_user((int)$other['user_id'], '✨ لقينالك حد يونسك', 'في حد حاسس زيك مستنيك تكلمه',
                     ['type' => 'conversation', 'conversation_id' => $convId]);

        json_out(['matched' => true, 'conversation_id' => $convId, 'shared_reasons' => (int)$other['shared']]);
    }],

    ['DELETE', '#^/match$#', function () {
        $u = auth_user();
        q('delete from match_queue where user_id = ?', [$u['id']]);
        json_out(['ok' => true]);
    }],

    // ================= Private conversations =================
    ['GET', '#^/conversations$#', function () {
        $u = auth_user();
        json_out(q(
            "select c.id, c.is_doctor,
                    o.id as other_id, o.nickname as other_nickname, o.avatar as other_avatar, o.avatar_color as other_color, o.role as other_role,
                    (o.last_seen > now() - interval '5 minutes') as other_online,
                    case when lm.kind = 'voice' then '🎤 رسالة صوتية' else lm.body end as last_body, lm.created_at as last_at,
                    (select count(*) from messages m where m.conversation_id = c.id and m.sender_id <> ? and m.read_at is null) as unread
             from conversations c
             join users o on o.id = case when c.user_a = ? then c.user_b else c.user_a end
             left join lateral (select body, kind, created_at from messages m where m.conversation_id = c.id order by id desc limit 1) lm on true
             where (c.user_a = ? or c.user_b = ?)
               and (c.is_doctor or ? <> 'kids')
               and not exists (select 1 from blocks b where b.blocker_id = ? and b.blocked_id = o.id)
             order by coalesce(lm.created_at, c.created_at) desc",
            [$u['id'], $u['id'], $u['id'], $u['id'], $u['age_group'], $u['id']]
        )->fetchAll());
    }],

    ['GET', '#^/conversations/(\d+)$#', function ($p) {
        $u = auth_user();
        $c = conversation_for($u, (int)$p[1]);
        $otherId = $c['user_a'] == $u['id'] ? $c['user_b'] : $c['user_a'];
        $o = q('select * from users where id = ?', [$otherId])->fetch();
        $otherThanks = thanks_count((int)$otherId);
        $iThanked = (bool)q('select 1 from thanks where from_user = ? and to_user = ?', [$u['id'], $otherId])->fetchColumn();
        $shared = q(
            'select r.title_ar, r.icon from user_reasons a join user_reasons b on a.reason_id = b.reason_id
             join reasons r on r.id = a.reason_id where a.user_id = ? and b.user_id = ?',
            [$u['id'], $otherId]
        )->fetchAll();
        json_out([
            'id' => (int)$c['id'],
            'is_doctor' => (bool)$c['is_doctor'],
            'other' => public_user($o) + [
                'bio'          => $o['bio'],
                'online'       => strtotime($o['last_seen']) > time() - 300,
                'thanks_count' => $otherThanks,
                'badge'        => badge_for($otherThanks),
            ],
            'shared_reasons' => $shared,
            'i_thanked'      => $iThanked,
            'can_voice'      => voice_allowed($u, $c),
        ]);
    }],

    ['GET', '#^/conversations/(\d+)/messages$#', function ($p) {
        $u = auth_user();
        conversation_for($u, (int)$p[1]);
        q('update messages set read_at = now() where conversation_id = ? and sender_id <> ? and read_at is null', [$p[1], $u['id']]);
        $rows = q(
            'select id, sender_id, body, kind, duration, created_at, read_at from messages
             where conversation_id = ? and id > ? order by id desc limit 200',
            [$p[1], input_int('after', 0, 0)]
        )->fetchAll();
        json_out(array_reverse($rows));
    }],

    ['POST', '#^/conversations/(\d+)/messages$#', function ($p) {
        $u = auth_user();
        $c = conversation_for($u, (int)$p[1]);
        $otherId = $c['user_a'] == $u['id'] ? (int)$c['user_b'] : (int)$c['user_a'];
        if (is_blocked_between((int)$u['id'], $otherId)) fail(403, 'مينفعش تبعت رسايل للشخص ده');
        require_private_chat($u, $c);
        throttle('msg:' . $u['id'], 30, 60);
        $body = clean_message(is_string(input('body')) ? input('body') : '');
        $crisis = moderate_message($u, $body, 'conversation:' . $c['id']);
        $id = q('insert into messages (conversation_id, sender_id, body) values (?, ?, ?) returning id', [$p[1], $u['id'], $body])->fetchColumn();
        notify_new_message($u, $otherId, (int)$c['id']);
        json_out(['id' => (int)$id, 'crisis' => $crisis], 201);
    }],

    // ================= Doctors =================
    ['GET', '#^/doctors$#', function () {
        auth_user();
        json_out(q(
            "select d.user_id, d.full_name, d.specialty, d.bio, d.available, u.avatar, u.avatar_color, (u.last_seen > now() - interval '5 minutes') as online,
                    (select min(s.starts_at) from doctor_slots s where s.doctor_id = d.user_id and s.starts_at > now()
                       and not exists (select 1 from bookings b where b.slot_id = s.id and b.status <> 'cancelled')) as next_slot
             from doctor_profiles d join users u on u.id = d.user_id
             where u.is_banned = false order by d.available desc, online desc"
        )->fetchAll());
    }],

    ['POST', '#^/doctors/(\d+)/chat$#', function ($p) {
        $u = auth_user();
        require_social($u);
        $doc = q("select d.* from doctor_profiles d join users u on u.id = d.user_id where d.user_id = ? and u.role = 'doctor'", [$p[1]])->fetch();
        if (!$doc) fail(404, 'الدكتور مش موجود');
        if (!$doc['available']) fail(409, 'الدكتور مش متاح دلوقتي، جرب بعدين');
        $a = min((int)$u['id'], (int)$p[1]);
        $b = max((int)$u['id'], (int)$p[1]);
        $id = q('select id from conversations where user_a = ? and user_b = ?', [$a, $b])->fetchColumn();
        if (!$id) {
            $id = q('insert into conversations (user_a, user_b, is_doctor) values (?, ?, true) returning id', [$a, $b])->fetchColumn();
        }
        json_out(['conversation_id' => (int)$id]);
    }],

    // ================= Meetups (خروجات) =================
    ['GET', '#^/meetups$#', function () {
        $u = auth_user();
        json_out(q(
            "select m.id, m.creator_id, m.title, m.description, m.place, m.city, m.meet_at, m.max_people, m.age_group,
                    u.nickname as creator_nickname, u.avatar as creator_avatar,
                    (select count(*) from meetup_members mm where mm.meetup_id = m.id) as members_count,
                    exists(select 1 from meetup_members mm where mm.meetup_id = m.id and mm.user_id = ?) as joined
             from meetups m join users u on u.id = m.creator_id
             where m.age_group = ? and m.meet_at > now()
               and not exists (select 1 from blocks b where b.blocker_id = ? and b.blocked_id = m.creator_id)
             order by m.meet_at",
            [$u['id'], $u['age_group'], $u['id']]
        )->fetchAll());
    }],

    ['POST', '#^/meetups$#', function () {
        $u = auth_user();
        if ($u['age_group'] !== 'adults') fail(403, 'الخروجات متاحة لـ 18 سنة وأكبر بس، عشان أمانك 💜');
        throttle('meetup:' . $u['id'], 5, 86400);
        verify_captcha();   // 19)
        $title = input_str('title', 80);
        $place = input_str('place', 120);
        $city  = input_str('city', 60);
        $meetAt = strtotime(input_str('meet_at', 40));
        if (mb_strlen($title) < 3 || $place === '' || $city === '') fail(422, 'اكتب العنوان والمكان والمدينة');
        if (!$meetAt || $meetAt < time() || $meetAt > time() + 180 * 86400) fail(422, 'اختار ميعاد في المستقبل (خلال 6 شهور)');
        $desc = input_str('description', 1000, true);
        if ($desc !== '') $desc = clean_message($desc);

        $id = (int)q(
            'insert into meetups (creator_id, title, description, place, city, meet_at, max_people, age_group)
             values (?, ?, ?, ?, ?, to_timestamp(?), ?, ?) returning id',
            [$u['id'], $title, $desc, $place, $city, $meetAt, input_int('max_people', 6, 2, 30), $u['age_group']]
        )->fetchColumn();
        q('insert into meetup_members (meetup_id, user_id) values (?, ?)', [$id, $u['id']]);
        json_out(['id' => $id], 201);
    }],

    ['POST', '#^/meetups/(\d+)/join$#', function ($p) {
        $u = auth_user();
        if ($u['age_group'] !== 'adults') fail(403, 'الخروجات متاحة لـ 18 سنة وأكبر بس');
        $m = q('select m.*, (select count(*) from meetup_members x where x.meetup_id = m.id) as cnt from meetups m where id = ?', [$p[1]])->fetch();
        if (!$m || $m['age_group'] !== $u['age_group']) fail(404, 'الخروجة مش موجودة');
        if ((int)$m['cnt'] >= (int)$m['max_people']) fail(409, 'العدد اكتمل');
        q('insert into meetup_members (meetup_id, user_id) values (?, ?) on conflict do nothing', [$p[1], $u['id']]);
        json_out(['ok' => true]);
    }],

    ['DELETE', '#^/meetups/(\d+)/join$#', function ($p) {
        $u = auth_user();
        q('delete from meetup_members where meetup_id = ? and user_id = ?', [$p[1], $u['id']]);
        json_out(['ok' => true]);
    }],

    // ================= Safety =================
    ['POST', '#^/reports$#', function () {
        $u = auth_user();
        throttle('report:' . $u['id'], 20, 3600);
        $target = input_int('user_id', 0, 0);
        $reason = input_str('reason', 300);
        if (!$target || $target === (int)$u['id'] || $reason === '') fail(422, 'بيانات البلاغ ناقصة');
        if (!q('select 1 from users where id = ?', [$target])->fetchColumn()) fail(404, 'المستخدم مش موجود');
        q('insert into reports (reporter_id, reported_user_id, context, reason) values (?, ?, ?, ?)',
          [$u['id'], $target, input_str('context', 1000, true), $reason]);
        // إيقاف تلقائي لو 5 ناس مختلفين بلّغوا
        $n = (int)q("select count(distinct reporter_id) from reports where reported_user_id = ? and status = 'open'", [$target])->fetchColumn();
        if ($n >= 5) q("update users set is_banned = true where id = ? and role = 'user'", [$target]);
        json_out(['ok' => true], 201);
    }],

    ['POST', '#^/blocks$#', function () {
        $u = auth_user();
        $target = input_int('user_id', 0, 0);
        if (!$target || $target === (int)$u['id']) fail(422, 'مستخدم غلط');
        if (!q('select 1 from users where id = ?', [$target])->fetchColumn()) fail(404, 'المستخدم مش موجود');
        q('insert into blocks (blocker_id, blocked_id) values (?, ?) on conflict do nothing', [$u['id'], $target]);
        json_out(['ok' => true], 201);
    }],
], require __DIR__ . '/routes_features.php', require __DIR__ . '/routes_admin.php');

function conversation_for(array $u, int $id): array
{
    $c = q('select * from conversations where id = ? and (user_a = ? or user_b = ?)', [$id, $u['id'], $u['id']])->fetch();
    if (!$c) fail(404, 'المحادثة مش موجودة');
    return $c;
}
