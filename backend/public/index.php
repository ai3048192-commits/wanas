<?php
declare(strict_types=1);

require __DIR__ . '/../src/bootstrap.php';

install_error_handlers();   // 24) الأخطاء بتتسجل في storage/logs ومش بتظهر لليوزر
send_security_headers();    // 21)
enforce_https();            // 12)
apply_cors();               // 20)

$path = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH) ?: '/';
$path = '/' . trim(preg_replace('#^/api#', '', $path), '/');
$method = $_SERVER['REQUEST_METHOD'] ?? 'GET';

// لوحة التحكم (صفحة HTML ثابتة) — شغالة مع Apache ومع php -S
if ($path === '/admin' || $path === '/admin/app.js') {
    $js = $path === '/admin/app.js';
    $rawPath = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH) ?: '/';
    if (!$js && !str_ends_with($rawPath, '/')) {
        header('Location: ' . $rawPath . '/', true, 301);   // عشان app.js يتحمل من /admin/
        exit;
    }
    header($js ? 'Content-Type: application/javascript; charset=utf-8' : 'Content-Type: text/html; charset=utf-8');
    header("Content-Security-Policy: default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; connect-src 'self'; img-src 'self' data: blob:; frame-ancestors 'none'; base-uri 'none'; form-action 'none'");
    readfile(__DIR__ . ($js ? '/admin/app.js' : '/admin/index.html'));
    exit;
}

try {
    $routes = array_merge(
        require __DIR__ . '/../src/routes.php',          // (بيضم routes_features + routes_admin)
        require __DIR__ . '/../src/routes_wanas2.php',   // مش لوحدك + دعم نفسي + أمان وثقة + انتشار
    );

    if ($path === '/' || $path === '/health') json_out(['app' => 'WANAS API', 'ok' => true]);

    wanas2_guards($method, $path);   // فترة تهدئة الجداد + مواعيد ساعة ونس (routes_wanas2.php)

    $pathMatched = false;
    foreach ($routes as [$m, $re, $handler]) {
        if (preg_match($re, $path, $params)) {
            $pathMatched = true;
            if ($m === $method) {
                $handler($params);
                exit;
            }
        }
    }
    fail($pathMatched ? 405 : 404, 'المسار مش موجود');
} catch (HttpError $e) {
    if (db_in_tx()) db()->rollBack();
    if ($e->status >= 500) app_log('error', $e->getMessage());
    $out = ['error' => $e->getMessage()];
    if ($e->errorCode) $out['code'] = $e->errorCode;
    json_out($out, $e->status);
} catch (Throwable $e) {
    if (db_in_tx()) db()->rollBack();
    // التفاصيل كاملة في اللوج بس — اليوزر بياخد رسالة عامة + رقم مرجعي
    app_log('error', get_class($e) . ': ' . $e->getMessage(), [
        'file'  => $e->getFile() . ':' . $e->getLine(),
        'trace' => array_slice(explode("\n", $e->getTraceAsString()), 0, 15),
    ]);
    json_out(['error' => 'حصلت مشكلة، جرب تاني', 'ref' => request_id()], 500);
}

function db_in_tx(): bool
{
    try {
        return db()->inTransaction();
    } catch (Throwable) {
        return false;
    }
}
