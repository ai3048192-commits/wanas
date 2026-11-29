<?php
// يحوّل مستخدم مسجل لأدمن (يقدر يدخل لوحة التحكم /admin):
// php tools/make_admin.php "nickname"
// وعشان ترجعه مستخدم عادي:  php tools/make_admin.php "nickname" --remove
require __DIR__ . '/../src/bootstrap.php';

$nick = $argv[1] ?? null;
if (!$nick) {
    fwrite(STDERR, "Usage: php tools/make_admin.php <nickname> [--remove]\n");
    exit(1);
}
$u = q('select id, age_group from users where lower(nickname) = lower(?)', [$nick])->fetch();
if (!$u) {
    fwrite(STDERR, "User not found\n");
    exit(1);
}
if (in_array('--remove', $argv, true)) {
    q("update users set role = 'user' where id = ?", [$u['id']]);
    echo "Done: $nick is a normal user again\n";
    exit(0);
}
if ($u['age_group'] !== 'adults') {
    fwrite(STDERR, "Admins must be adult accounts (18+)\n");
    exit(1);
}
q("update users set role = 'admin' where id = ?", [$u['id']]);
echo "Done: $nick is now an admin. Open " . (env('PUBLIC_URL') ?: 'http://localhost:8000') . "/admin/\n";
