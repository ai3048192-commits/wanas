<?php
// يحوّل مستخدم مسجل لدكتور نفسي:
// php tools/make_doctor.php "nickname" "د. الاسم" "التخصص" "نبذة"
require __DIR__ . '/../src/bootstrap.php';

[, $nick, $name, $spec, $bio] = $argv + [null, null, null, null, ''];
if (!$nick || !$name || !$spec) {
    fwrite(STDERR, "Usage: php tools/make_doctor.php <nickname> <full_name> <specialty> [bio]\n");
    exit(1);
}
$id = q('select id from users where nickname = ?', [$nick])->fetchColumn();
if (!$id) {
    fwrite(STDERR, "User not found\n");
    exit(1);
}
q("update users set role = 'doctor' where id = ?", [$id]);
q('insert into doctor_profiles (user_id, full_name, specialty, bio) values (?, ?, ?, ?)
   on conflict (user_id) do update set full_name = excluded.full_name, specialty = excluded.specialty, bio = excluded.bio',
  [$id, $name, $spec, $bio]);
echo "Done: $nick is now a doctor\n";
