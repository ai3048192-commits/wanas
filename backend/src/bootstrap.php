<?php
declare(strict_types=1);

// ---------- .env ----------
$envFile = dirname(__DIR__) . '/.env';
if (is_file($envFile)) {
    foreach (file($envFile, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES) as $line) {
        $line = trim($line);
        if ($line === '' || $line[0] === '#' || !str_contains($line, '=')) continue;
        [$k, $v] = array_map('trim', explode('=', $line, 2));
        $_ENV[$k] = trim($v, "\"'");
    }
}

function env(string $key, ?string $default = null): ?string
{
    return $_ENV[$key] ?? getenv($key) ?: $default;
}

require __DIR__ . '/moderation.php';
require __DIR__ . '/push.php';

require __DIR__ . '/security.php';

// ---------- Database (Supabase Postgres) ----------
function db(): PDO
{
    static $pdo = null;
    if ($pdo === null) {
        $dsn = sprintf(
            'pgsql:host=%s;port=%s;dbname=%s;sslmode=require',
            env('DB_HOST'), env('DB_PORT', '5432'), env('DB_NAME', 'postgres')
        );
        $pdo = new PDO($dsn, env('DB_USER'), env('DB_PASS'), [
            PDO::ATTR_ERRMODE            => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            // مهم مع Supabase transaction pooler (port 6543)
            PDO::ATTR_EMULATE_PREPARES   => true,
        ]);
    }
    return $pdo;
}

function q(string $sql, array $params = []): PDOStatement
{
    $st = db()->prepare($sql);
    $st->execute($params);
    return $st;
}

// ---------- HTTP helpers ----------
final class HttpError extends Exception
{
    /** $errorCode: كود ثابت للتطبيق (زي "captcha") عشان يعرف يتصرف */
    public function __construct(public int $status, string $message, public ?string $errorCode = null)
    {
        parent::__construct($message);
    }
}

function fail(int $status, string $message, ?string $code = null): never
{
    throw new HttpError($status, $message, $code);
}

/**
 * 15) Output: JSON بس، UTF-8 سليم، ورموز HTML متهربة (< > & ' ")
 * عشان لو أي حاجة اتعرضت في webview/متصفح ما تتنفذش كـ HTML.
 */
function json_out(mixed $data, int $status = 200): never
{
    $json = json_encode(
        $data,
        JSON_UNESCAPED_UNICODE | JSON_HEX_TAG | JSON_HEX_AMP | JSON_HEX_APOS | JSON_HEX_QUOT
        | JSON_INVALID_UTF8_SUBSTITUTE | JSON_PRESERVE_ZERO_FRACTION
    );
    if ($json === false) {
        app_log('error', 'json_encode failed: ' . json_last_error_msg());
        $status = 500;
        $json = '{"error":"حصلت مشكلة، جرب تاني"}';
    }
    if (!headers_sent()) {
        http_response_code($status);
        header('Content-Type: application/json; charset=utf-8');
    }
    echo $json;
    exit;
}

const MAX_BODY_BYTES = 64 * 1024;

function body(): array
{
    static $b = null;
    if ($b === null) {
        $raw = file_get_contents('php://input', false, null, 0, MAX_BODY_BYTES + 1) ?: '';
        if (strlen($raw) > MAX_BODY_BYTES) fail(413, 'البيانات كبيرة أوي');
        if ($raw === '') return $b = [];
        $ct = strtolower($_SERVER['CONTENT_TYPE'] ?? '');
        if (!str_starts_with($ct, 'application/json')) fail(415, 'لازم البيانات تكون JSON');
        $b = json_decode($raw, true, 16);
        if (!is_array($b) || array_is_list($b) && $b !== []) fail(400, 'البيانات مش مظبوطة');
    }
    return $b;
}

function input(string $key, mixed $default = null): mixed
{
    // GET → query string بس. غير كده → JSON body بس (عشان باسوردات ما تتبعتش في الـ URL)
    if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'GET') return $_GET[$key] ?? $default;
    return body()[$key] ?? $default;
}

// ---------- Auth ----------
function issue_token(int $userId): string
{
    $token = bin2hex(random_bytes(32));
    q('insert into sessions (token_hash, user_id) values (?, ?)', [hash('sha256', $token), $userId]);
    return $token;
}

function auth_user(): array
{
    static $user = null;
    if ($user) return $user;

    $h = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '';
    if (!preg_match('/^Bearer\s+([a-f0-9]{64})$/i', $h, $m)) fail(401, 'لازم تسجل دخول الأول');

    $user = q(
        'select u.* from sessions s join users u on u.id = s.user_id
         where s.token_hash = ? and s.expires_at > now()',
        [hash('sha256', $m[1])]
    )->fetch();

    if (!$user) fail(401, 'الجلسة انتهت، سجل دخول تاني');
    if ($user['is_banned']) fail(403, 'الحساب ده موقوف بسبب مخالفة القواعد');

    q('update users set last_seen = now() where id = ?', [$user['id']]);
    return $user;
}

function public_user(array $u): array
{
    return [
        'id'           => (int)$u['id'],
        'nickname'     => $u['nickname'],
        'avatar'       => $u['avatar'],
        'avatar_color' => $u['avatar_color'],
        'role'         => $u['role'],
        'is_trusted'   => (bool)($u['is_trusted'] ?? false),
    ];
}

// ---------- Roles & child safety ----------
function is_staff(array $u): bool
{
    return in_array($u['role'], ['admin', 'moderator'], true);
}

function require_role(array $u, string ...$roles): void
{
    if (!in_array($u['role'], $roles, true)) fail(403, 'مش مسموحلك تعمل كده');
}

/** الأطفال مينفعش يكلموا حد قبل موافقة ولي الأمر */
function require_social(array $u): void
{
    if ($u['age_group'] === 'kids' && !db_bool($u['parent_consent'])) {
        fail(403, 'لازم ولي أمرك يوافق الأول عشان تقدر تكلم حد 💜');
    }
}

function require_not_muted(array $u): void
{
    if ($u['muted_until'] && strtotime($u['muted_until']) > time()) {
        fail(403, 'مش هتقدر تبعت رسايل لحد ' . date('H:i', strtotime($u['muted_until'])) . ' بسبب مخالفة القواعد');
    }
}

function db_bool(mixed $v): bool
{
    return $v === true || $v === 't' || $v === 1 || $v === '1' || $v === 'true';
}

/** "شكراً إنك سمعتني": شارة حسب عدد الناس اللي شكروك */
function badge_for(int $thanks): ?string
{
    if ($thanks >= 25) return '🏅 أحسن ونيس';
    if ($thanks >= 5) return '🎧 بيعرف يسمع';
    return null;
}

function thanks_count(int $userId): int
{
    return (int)q('select count(*) from thanks where to_user = ?', [$userId])->fetchColumn();
}

function public_url(): string
{
    $u = env('PUBLIC_URL');
    if ($u) return rtrim($u, '/');
    $https = ($_SERVER['HTTPS'] ?? '') === 'on' || ($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') === 'https';
    return ($https ? 'https://' : 'http://') . ($_SERVER['HTTP_HOST'] ?? 'localhost:8000');
}

function age_group_for(int $birthYear): string
{
    $age = (int)date('Y') - $birthYear;
    if ($age < 8 || $age > 50) fail(422, 'ونس متاح للأعمار من 8 لـ 50 سنة');
    return $age <= 12 ? 'kids' : ($age <= 17 ? 'teens' : 'adults');
}

// ---------- Message safety ----------
/**
 * بيحمي هوية المستخدمين: بيمنع أرقام التليفون واللينكات والإيميلات،
 * وبيخفي الشتايم.
 */
function clean_message(string $text): string
{
    $text = clean_text($text, 2000, true);
    if ($text === '') fail(422, 'الرسالة فاضية');
    if (mb_strlen($text) > 1000) fail(422, 'الرسالة طويلة أوي (الحد 1000 حرف)');

    // أرقام عربي → إنجليزي عشان الفحص
    $normalized = strtr($text, ['٠'=>'0','١'=>'1','٢'=>'2','٣'=>'3','٤'=>'4','٥'=>'5','٦'=>'6','٧'=>'7','٨'=>'8','٩'=>'9']);
    $digitsOnly = preg_replace('/[\s\-\.\(\)\+]/u', '', $normalized);

    if (preg_match('/\d{8,}/', $digitsOnly)) {
        fail(422, 'عشان أمانك، ممنوع تبعت أرقام تليفون في ونس 💜');
    }
    if (preg_match('~(https?://|www\.|\.com\b|\.net\b|@[a-z0-9_]{3,}|[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,})~iu', $normalized)) {
        fail(422, 'عشان أمانك، ممنوع تبعت لينكات أو حسابات أو إيميلات 💜');
    }

    return mask_bad_words($text);
}

function is_blocked_between(int $a, int $b): bool
{
    return (bool)q(
        'select 1 from blocks where (blocker_id = ? and blocked_id = ?) or (blocker_id = ? and blocked_id = ?)',
        [$a, $b, $b, $a]
    )->fetchColumn();
}
