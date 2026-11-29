<?php
declare(strict_types=1);

/**
 * طبقة الأمان بتاعة ونس:
 *  - تسجيل الأخطاء في ملف (من غير ما تظهر لليوزر)
 *  - HTTPS + Security headers + CORS allowlist
 *  - تنضيف الـ input
 *  - Rate limiting
 *  - سياسة كلمة السر + الـ hashing
 *  - Captcha
 */

// =========================================================
//  24) Logging — كل الأخطاء بتتسجل عندنا، واليوزر بيشوف رسالة عامة بس
// =========================================================
function request_id(): string
{
    static $id = null;
    return $id ??= bin2hex(random_bytes(6));
}

function log_path(): string
{
    $dir = env('LOG_DIR') ?: dirname(__DIR__) . '/storage/logs';
    if (!is_dir($dir)) @mkdir($dir, 0750, true);
    return $dir . '/app-' . gmdate('Y-m-d') . '.log';
}

/** بيكتب سطر JSON في ملف اللوج. ممنوع نبعتله باسوردات أو توكنز. */
function app_log(string $level, string $message, array $context = []): void
{
    $line = json_encode([
        'time'   => gmdate('c'),
        'level'  => $level,
        'req'    => request_id(),
        'method' => $_SERVER['REQUEST_METHOD'] ?? 'CLI',
        'path'   => parse_url($_SERVER['REQUEST_URI'] ?? '', PHP_URL_PATH),
        'ip'     => client_ip_hash(),
        'msg'    => $message,
        'ctx'    => $context,
    ], JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_INVALID_UTF8_SUBSTITUTE | JSON_PARTIAL_OUTPUT_ON_ERROR);

    if (@file_put_contents(log_path(), $line . PHP_EOL, FILE_APPEND | LOCK_EX) === false) {
        error_log('[WANAS] ' . $line); // fallback لو الفولدر مش قابل للكتابة
    }
}

function install_error_handlers(): void
{
    ini_set('display_errors', '0');
    ini_set('display_startup_errors', '0');
    ini_set('log_errors', '1');
    // ما نسجلش arguments الدوال في الـ stack trace (ممكن يكون فيها باسوردات)
    ini_set('zend.exception_ignore_args', '1');
    error_reporting(E_ALL);

    // أي warning/notice يتحول لـ exception عشان يتسجل وما يطلعش في الـ response
    set_error_handler(function (int $no, string $str, string $file, int $line): bool {
        if (!(error_reporting() & $no)) return false;
        throw new ErrorException($str, 0, $no, $file, $line);
    });

    $key = (string)env('APP_KEY', '');
    if (strlen($key) < 32 || str_starts_with($key, 'CHANGE_ME')) {
        app_log('warning', 'APP_KEY is missing or weak — set a random 64-hex value in .env');
    }

    register_shutdown_function(function (): void {
        $e = error_get_last();
        if ($e && in_array($e['type'], [E_ERROR, E_PARSE, E_CORE_ERROR, E_COMPILE_ERROR], true)) {
            app_log('critical', $e['message'], ['file' => $e['file'], 'line' => $e['line']]);
            if (!headers_sent()) {
                http_response_code(500);
                header('Content-Type: application/json; charset=utf-8');
            }
            echo json_encode(['error' => 'حصلت مشكلة، جرب تاني', 'ref' => request_id()], JSON_UNESCAPED_UNICODE);
        }
    });
}

// =========================================================
//  12) HTTPS
// =========================================================
function is_https(): bool
{
    if (($_SERVER['HTTPS'] ?? '') !== '' && strtolower($_SERVER['HTTPS']) !== 'off') return true;
    if ((int)($_SERVER['SERVER_PORT'] ?? 0) === 443) return true;
    if (env('TRUST_PROXY') === 'true' && strtolower($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') === 'https') return true;
    return false;
}

function enforce_https(): void
{
    if (env('FORCE_HTTPS', 'true') !== 'true' || is_https() || PHP_SAPI === 'cli-server') return;

    $host = preg_replace('/[^a-z0-9.\-:]/i', '', $_SERVER['HTTP_HOST'] ?? '');
    if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'GET' && $host !== '') {
        header('Location: https://' . $host . ($_SERVER['REQUEST_URI'] ?? '/'), true, 301);
        exit;
    }
    // POST/PUT على http: نرفض بدل ما نحوّل (عشان البيانات ما تتبعتش مكشوفة تاني)
    json_out(['error' => 'لازم تستخدم اتصال آمن (HTTPS)'], 403);
}

// =========================================================
//  21) Security headers
// =========================================================
function send_security_headers(): void
{
    header_remove('X-Powered-By');
    header('X-Content-Type-Options: nosniff');
    header('X-Frame-Options: DENY');
    header('Referrer-Policy: no-referrer');
    header("Content-Security-Policy: default-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'");
    header('Permissions-Policy: camera=(), microphone=(), geolocation=(), payment=(), usb=()');
    header('Cross-Origin-Resource-Policy: same-origin');
    header('Cross-Origin-Opener-Policy: same-origin');
    header('Cache-Control: no-store, max-age=0');
    header('Pragma: no-cache');
    header('X-Request-Id: ' . request_id());
    if (is_https()) {
        header('Strict-Transport-Security: max-age=31536000; includeSubDomains; preload');
    }
}

// =========================================================
//  20) CORS — allowlist بدل "*"
//  تطبيق الموبايل مش محتاج CORS أصلاً، فالافتراضي إن مفيش أي origin مسموح.
// =========================================================
function apply_cors(): void
{
    $origin  = $_SERVER['HTTP_ORIGIN'] ?? '';
    $allowed = array_filter(array_map('trim', explode(',', env('CORS_ORIGINS', ''))));
    header('Vary: Origin');

    // نفس السيرفر (لوحة التحكم /admin وصفحة موافقة ولي الأمر) دايماً مسموح
    $self = (is_https() ? 'https://' : 'http://') . ($_SERVER['HTTP_HOST'] ?? '');
    $ok = $origin !== '' && ($origin === $self || in_array($origin, $allowed, true));
    if ($ok) {
        header('Access-Control-Allow-Origin: ' . $origin);
        header('Access-Control-Allow-Headers: Content-Type, Authorization');
        header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE');
        header('Access-Control-Max-Age: 600');
    }

    if (($_SERVER['REQUEST_METHOD'] ?? '') === 'OPTIONS') {
        http_response_code($ok ? 204 : 403);
        exit;
    }
    // نفس الدومين (زي فورم موافقة ولي الأمر) مش cross-origin أصلاً
    $sameOrigin = $origin !== '' && strcasecmp((string)parse_url($origin, PHP_URL_HOST) . (parse_url($origin, PHP_URL_PORT) ? ':' . parse_url($origin, PHP_URL_PORT) : ''), (string)($_SERVER['HTTP_HOST'] ?? '')) === 0;
    // طلب من متصفح من origin مش مسموح → نرفضه
    // ("null" بيتبعت من فورم HTML عادي مع no-referrer — مش بنديله CORS headers فمش هيقدر يقرا الرد)
    if ($origin !== '' && $origin !== 'null' && !$ok && !$sameOrigin) {
        json_out(['error' => 'Origin not allowed'], 403);
    }
}

// =========================================================
//  13) تنضيف الـ input
// =========================================================
/**
 * بينضف أي نص جاي من اليوزر:
 *  UTF-8 سليم، من غير control chars، من غير HTML tags،
 *  من غير حروف مخفية/عكس اتجاه (zero-width, bidi override)، ومقصوص على طول معين.
 */
function clean_text(mixed $value, int $maxLen, bool $multiline = false): string
{
    if (is_array($value) || is_object($value)) return '';
    $s = (string)$value;
    $s = mb_scrub($s, 'UTF-8');
    if (class_exists('Normalizer')) $s = Normalizer::normalize($s, Normalizer::FORM_C) ?: $s;

    // حروف مخفية بتستخدم في التحايل (zero-width / bidi overrides / BOM)
    $s = preg_replace('/[\x{200B}-\x{200F}\x{202A}-\x{202E}\x{2060}-\x{206F}\x{FEFF}]/u', '', $s) ?? '';
    // control characters (بنسيب \n لو multiline)
    $s = $multiline
        ? preg_replace('/[^\P{C}\n]/u', '', str_replace(["\r\n", "\r"], "\n", $s))
        : preg_replace('/\p{C}/u', ' ', $s);
    $s = strip_tags((string)$s);

    $s = $multiline
        ? preg_replace(["/[ \t]+/u", "/\n{3,}/u"], [' ', "\n\n"], $s)
        : preg_replace('/\s+/u', ' ', $s);

    return mb_substr(trim((string)$s), 0, $maxLen);
}

function input_str(string $key, int $maxLen, bool $multiline = false, string $default = ''): string
{
    $v = input($key);
    return $v === null ? $default : clean_text($v, $maxLen, $multiline);
}

function input_int(string $key, int $default = 0, int $min = PHP_INT_MIN, int $max = PHP_INT_MAX): int
{
    $v = input($key);
    if ($v === null || $v === '' || !is_scalar($v) || filter_var($v, FILTER_VALIDATE_INT) === false) return $default;
    return max($min, min($max, (int)$v));
}

/** list of positive ints فقط */
function input_ids(string $key, int $limit): array
{
    $v = input($key);
    if (!is_array($v)) return [];
    $ids = [];
    foreach ($v as $x) {
        if (is_scalar($x) && filter_var($x, FILTER_VALIDATE_INT, ['options' => ['min_range' => 1]]) !== false) {
            $ids[(int)$x] = true;
        }
    }
    return array_slice(array_keys($ids), 0, $limit);
}

// =========================================================
//  15) Output validation — بنرجع بس الحقول المسموحة
// =========================================================
function pick(array|false|null $row, array $keys): ?array
{
    if (!$row) return null;
    return array_intersect_key($row, array_flip($keys));
}

function pick_all(array $rows, array $keys): array
{
    return array_map(fn($r) => pick($r, $keys), $rows);
}

// =========================================================
//  16) Rate limiting
// =========================================================
function client_ip(): string
{
    if (env('TRUST_PROXY') === 'true') {
        foreach (['HTTP_CF_CONNECTING_IP', 'HTTP_X_REAL_IP', 'HTTP_X_FORWARDED_FOR'] as $h) {
            if (!empty($_SERVER[$h])) {
                $ip = trim(explode(',', $_SERVER[$h])[0]);
                if (filter_var($ip, FILTER_VALIDATE_IP)) return $ip;
            }
        }
    }
    return $_SERVER['REMOTE_ADDR'] ?? '0.0.0.0';
}

/** بنخزن hash للـ IP مش الـ IP نفسه، عشان خصوصية اليوزرز */
function client_ip_hash(): string
{
    return substr(hash_hmac('sha256', client_ip(), env('APP_KEY', 'wanas')), 0, 16);
}

function rl_key(string $key): string
{
    return hash_hmac('sha256', $key, env('APP_KEY', 'wanas'));
}

/** بيرمي 429 لو عدد المحاولات في الفترة دي وصل للحد */
function throttle_check(string $key, int $max, int $windowSec): void
{
    $row = q(
        "select count(*) as n, extract(epoch from min(created_at)) as first
         from rate_limits where key = ? and created_at > now() - make_interval(secs => ?)",
        [rl_key($key), $windowSec]
    )->fetch();

    if ((int)$row['n'] >= $max) {
        $retry = max(1, (int)ceil((float)$row['first'] + $windowSec - time()));
        header('Retry-After: ' . $retry);
        app_log('warning', 'rate_limited', ['bucket' => explode(':', $key)[0]]);
        fail(429, 'محاولات كتير، استنى ' . max(1, (int)round($retry / 60)) . ' دقيقة وجرب تاني');
    }
}

function throttle_hit(string $key): void
{
    q('insert into rate_limits (key) values (?)', [rl_key($key)]);
    if (random_int(1, 100) === 1) {
        q("delete from rate_limits where created_at < now() - interval '1 day'");
        q('delete from captchas where expires_at < now()');
    }
}

function throttle_clear(string $key): void
{
    q('delete from rate_limits where key = ?', [rl_key($key)]);
}

/** check + hit في خطوة واحدة (للـ endpoints اللي كل طلب فيها بيتحسب) */
function throttle(string $key, int $max, int $windowSec): void
{
    throttle_check($key, $max, $windowSec);
    throttle_hit($key);
}

// =========================================================
//  17) سياسة كلمة السر القوية  +  18) الـ Hashing
// =========================================================
const COMMON_PASSWORDS = [
    '12345678', '123456789', '1234567890', 'password', 'password1', 'password123', 'qwerty123',
    'qwertyuiop', '11111111', '00000000', '12121212', '87654321', 'abc12345', 'abcd1234',
    'iloveyou1', 'admin123', 'welcome1', 'letmein1', 'football1', 'monkey123', '1q2w3e4r',
    'zaq12wsx', 'passw0rd', 'p@ssw0rd', 'wanas123', 'wanas1234', 'ونس12345',
];

/** بيرجع رسالة المشكلة، أو null لو كلمة السر قوية */
function password_problem(string $password, string $nickname = ''): ?string
{
    $len = mb_strlen($password);
    if ($len < 8)   return 'كلمة السر لازم 8 حروف على الأقل';
    if ($len > 128) return 'كلمة السر طويلة أوي';
    if (!preg_match('/\p{L}/u', $password)) return 'كلمة السر لازم يكون فيها حروف';
    if (!preg_match('/\p{N}/u', $password)) return 'كلمة السر لازم يكون فيها أرقام';
    if (!preg_match('/[^\p{L}\p{N}]/u', $password) && $len < 12) {
        return 'ضيف رمز (زي ! @ # _) أو خلّي كلمة السر 12 حرف أو أكتر';
    }
    if (count(array_unique(mb_str_split($password))) < 4) return 'كلمة السر فيها تكرار كتير';

    $lower = mb_strtolower($password);
    if (in_array($lower, COMMON_PASSWORDS, true)) return 'كلمة السر دي مشهورة وسهل تتخمن، اختار غيرها';
    if (preg_match('/^(?:0123|1234|2345|3456|4567|5678|6789|abcd|qwer|asdf)/', $lower) && $len < 12) {
        return 'كلمة السر سهلة التخمين، اختار غيرها';
    }

    $nick = mb_strtolower(preg_replace('/\s+/u', '', $nickname) ?? '');
    if ($nick !== '' && mb_strlen($nick) >= 3 && str_contains(preg_replace('/\s+/u', '', $lower), $nick)) {
        return 'كلمة السر مينفعش يكون فيها اسمك المستعار';
    }
    return null;
}

/** hash وهمي بنعمل عليه verify لو الاسم مش موجود (عشان التوقيت يبقى واحد) */
const DUMMY_PASSWORD_HASH = '$argon2id$v=19$m=65536,t=4,p=1$SGQxWGtQTWlTZWRHelljcw$RYsfEGK5keyltUyjWt5OUHgT3zJdtY2KXN5iJg4oFIQ';

function password_algo(): string|int|null
{
    return defined('PASSWORD_ARGON2ID') ? PASSWORD_ARGON2ID : PASSWORD_BCRYPT;
}

function password_opts(): array
{
    return password_algo() === PASSWORD_BCRYPT
        ? ['cost' => 12]
        : ['memory_cost' => 65536, 'time_cost' => 4, 'threads' => 1];
}

function hash_password(string $password): string
{
    // bcrypt بيقص بعد 72 byte، فبنعمل pre-hash لو هنستخدمه
    if (password_algo() === PASSWORD_BCRYPT) $password = base64_encode(hash('sha384', $password, true));
    return password_hash($password, password_algo(), password_opts());
}

function check_password(string $password, string $hash): bool
{
    if (str_starts_with($hash, '$argon2')) return password_verify($password, $hash);
    // bcrypt: جرب الـ pre-hashed (الجديد) وبعدين الخام (حسابات قديمة)
    return password_verify(base64_encode(hash('sha384', $password, true)), $hash)
        || password_verify($password, $hash);
}

// =========================================================
//  19) Captcha (self-hosted — من غير Google ولا تتبع، مناسب لتطبيق مجهول الهوية)
// =========================================================
const CAPTCHA_CHARS = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const CAPTCHA_TTL   = 300;

function captcha_create(): array
{
    if (!function_exists('imagecreatetruecolor')) {
        app_log('error', 'GD extension missing — captcha disabled');
        fail(503, 'الخدمة مش متاحة دلوقتي');
    }

    $code = '';
    for ($i = 0; $i < 5; $i++) $code .= CAPTCHA_CHARS[random_int(0, strlen(CAPTCHA_CHARS) - 1)];

    $id = bin2hex(random_bytes(16));
    q("insert into captchas (id, answer_hash, expires_at) values (?, ?, now() + make_interval(secs => ?))",
      [$id, hash_hmac('sha256', $code, env('APP_KEY', 'wanas')), CAPTCHA_TTL]);

    return ['captcha_id' => $id, 'image' => 'data:image/png;base64,' . base64_encode(captcha_png($code)), 'expires_in' => CAPTCHA_TTL];
}

function captcha_png(string $code): string
{
    // بنرسم صغير وبعدين نكبّر (الخط الـ built-in صغير)، ونضيف تشويش
    $w = 110; $h = 36;
    $small = imagecreatetruecolor($w, $h);
    imagefill($small, 0, 0, imagecolorallocate($small, 255, 248, 241));

    for ($i = 0; $i < 6; $i++) {
        $c = imagecolorallocate($small, random_int(150, 210), random_int(140, 200), random_int(180, 230));
        imageline($small, random_int(0, $w), random_int(0, $h), random_int(0, $w), random_int(0, $h), $c);
    }
    $x = 8;
    foreach (str_split($code) as $ch) {
        $c = imagecolorallocate($small, random_int(40, 110), random_int(30, 90), random_int(120, 170));
        imagestring($small, 5, $x, random_int(4, 16), $ch, $c);
        $x += random_int(17, 21);
    }
    for ($i = 0; $i < 120; $i++) {
        $c = imagecolorallocate($small, random_int(90, 200), random_int(90, 200), random_int(90, 200));
        imagesetpixel($small, random_int(0, $w - 1), random_int(0, $h - 1), $c);
    }

    $big = imagecreatetruecolor($w * 2, $h * 2);
    imagecopyresampled($big, $small, 0, 0, 0, 0, $w * 2, $h * 2, $w, $h);
    $wave = imagecreatetruecolor($w * 2, $h * 2);
    imagefill($wave, 0, 0, imagecolorallocate($wave, 255, 248, 241));
    $phase = random_int(0, 100) / 10;
    for ($col = 0; $col < $w * 2; $col++) {
        imagecopy($wave, $big, $col, (int)(sin($col / 14 + $phase) * 4), $col, 0, 1, $h * 2);
    }

    ob_start();
    imagepng($wave);
    return (string)ob_get_clean();
}

/** بيتحقق من الـ captcha ويمسحها (تتستخدم مرة واحدة بس) */
function verify_captcha(): void
{
    if (env('CAPTCHA_ENABLED', 'true') !== 'true') return;

    $id     = (string)input('captcha_id', '');
    $answer = strtoupper(preg_replace('/\s+/', '', clean_text(input('captcha_answer', ''), 10)) ?? '');
    if (!preg_match('/^[a-f0-9]{32}$/', $id) || $answer === '') fail(422, 'اكتب الحروف اللي في الصورة', 'captcha');

    $row = q('delete from captchas where id = ? returning answer_hash, expires_at > now() as valid', [$id])->fetch();
    if (!$row || !in_array($row['valid'], [true, 't', 1, '1'], true)) fail(422, 'الصورة انتهت، جرب واحدة جديدة', 'captcha');
    if (!hash_equals($row['answer_hash'], hash_hmac('sha256', $answer, env('APP_KEY', 'wanas')))) {
        fail(422, 'الحروف مش مظبوطة، جرب تاني', 'captcha');
    }
}
