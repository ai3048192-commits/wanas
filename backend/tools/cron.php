<?php
// مهام دورية — شغّلها كل 5 دقايق:
//   */5 * * * * php /path/to/backend/tools/cron.php
//
//  - تذكير بالجلسة قبلها بـ 30 دقيقة (للمستخدم والدكتور)
//  - الحجوزات اللي متدفعتش خلال ساعتين بتتلغي عشان الميعاد يرجع متاح
//  - الجلسات اللي عدت بتتعلم "خلصت"
require __DIR__ . '/../src/bootstrap.php';

$due = q(
    "select b.id, b.user_id, b.doctor_id, s.starts_at from bookings b join doctor_slots s on s.id = b.slot_id
     where b.status = 'confirmed' and b.reminded = false
       and s.starts_at between now() and now() + interval '30 minutes'"
)->fetchAll();
foreach ($due as $b) {
    $conv = q('select id from conversations where user_a = least(?::bigint, ?::bigint) and user_b = greatest(?::bigint, ?::bigint)',
              [$b['user_id'], $b['doctor_id'], $b['user_id'], $b['doctor_id']])->fetchColumn();
    $data = ['type' => 'conversation', 'conversation_id' => (int)$conv];
    push_to_user((int)$b['user_id'], '⏰ جلستك قربت', 'جلستك مع الدكتور الساعة ' . date('H:i', strtotime($b['starts_at'])), $data);
    push_to_user((int)$b['doctor_id'], '⏰ جلسة قربت', 'عندك جلسة الساعة ' . date('H:i', strtotime($b['starts_at'])), $data);
    q('update bookings set reminded = true where id = ?', [$b['id']]);
}

$expired = q(
    "update bookings set status = 'cancelled'
     where status = 'awaiting_payment' and payment_ref = '' and created_at < now() - interval '2 hours'
     returning user_id"
)->fetchAll(PDO::FETCH_COLUMN);
foreach ($expired as $uid) {
    push_to_user((int)$uid, '📅 الحجز اتلغى', 'الحجز اتلغى عشان الدفع موصلش خلال ساعتين. تقدر تحجز تاني.', ['type' => 'booking']);
}

$done = q(
    "update bookings b set status = 'done' from doctor_slots s, doctor_profiles d
     where s.id = b.slot_id and d.user_id = b.doctor_id and b.status = 'confirmed'
       and s.starts_at + make_interval(mins => d.session_minutes) < now()"
)->rowCount();

echo date('c') . ' reminders=' . count($due) . ' expired=' . count($expired) . " done=$done\n";
// الإشعارات بتتبعت في register_shutdown_function بعد السطر ده
