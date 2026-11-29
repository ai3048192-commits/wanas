<?php
// يعمل حساب أدمن بالإيميل (أو يربط الإيميل بحساب موجود ويخليه أدمن):
//   php tools/create_admin.php                         ← بياخد ADMIN_EMAIL من .env
//   php tools/create_admin.php you@example.com
//   php tools/create_admin.php you@example.com "الاسم_المستعار"   ← يربط الإيميل بحساب موجود
// كلمة السر بتتكتب وقت التشغيل (مش في الأمر عشان ما تتسجلش في الـ history).
require __DIR__ . '/../src/bootstrap.php';

$email = strtolower(trim($argv[1] ?? (string)env('ADMIN_EMAIL', '')));
if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
    fwrite(STDERR, "Usage: php tools/create_admin.php <email> [nickname]   (or set ADMIN_EMAIL in .env)\n");
    exit(1);
}
$nick = $argv[2] ?? null;

function read_password(string $prompt): string
{
    fwrite(STDOUT, $prompt);
    $isWin = stripos(PHP_OS_FAMILY, 'Windows') !== false;
    if (!$isWin) @shell_exec('stty -echo');
    $p = rtrim((string)fgets(STDIN), "\r\n");
    if (!$isWin) { @shell_exec('stty echo'); fwrite(STDOUT, "\n"); }
    return $p;
}

$existing = q('select id, nickname, age_group from users where lower(email) = ?', [$email])->fetch();
if (!$existing && $nick) {
    $existing = q('select id, nickname, age_group from users where lower(nickname) = lower(?)', [$nick])->fetch();
    if (!$existing) { fwrite(STDERR, "User '$nick' not found\n"); exit(1); }
}

if ($existing) {
    if ($existing['age_group'] !== 'adults') { fwrite(STDERR, "Admins must be adult accounts (18+)\n"); exit(1); }
    q("update users set email = ?, role = 'admin', is_banned = false where id = ?", [$email, $existing['id']]);
    $p = read_password("New password (leave empty to keep the current one): ");
    if ($p !== '') {
        if ($problem = password_problem($p, $existing['nickname'])) { fwrite(STDERR, "Weak password: $problem\n"); exit(1); }
        q('update users set password_hash = ? where id = ?', [hash_password($p), $existing['id']]);
        q('delete from sessions where user_id = ?', [$existing['id']]);
    }
    echo "Done: {$existing['nickname']} <$email> is an admin.\n";
} else {
    $nick = 'الإدارة';
    for ($i = 2; q('select 1 from users where lower(nickname) = lower(?)', [$nick])->fetchColumn(); $i++) $nick = "الإدارة $i";
    $p = read_password("Password for $email: ");
    if ($problem = password_problem($p, $nick)) { fwrite(STDERR, "Weak password: $problem\n"); exit(1); }
    if (read_password("Repeat password: ") !== $p) { fwrite(STDERR, "Passwords don't match\n"); exit(1); }
    q("insert into users (nickname, email, password_hash, birth_year, age_group, role, avatar)
       values (?, ?, ?, ?, 'adults', 'admin', '🌙')",
      [$nick, $email, hash_password($p), (int)date('Y') - 30]);
    echo "Done: admin account created (nickname: $nick, email: $email).\n";
}
echo "Open " . (env('PUBLIC_URL') ?: 'http://localhost:8000') . "/admin/ and log in with the email.\n";
