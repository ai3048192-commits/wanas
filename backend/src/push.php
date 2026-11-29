<?php
declare(strict_types=1);

/**
 * إشعارات Firebase Cloud Messaging (HTTP v1).
 * محتاج FCM_SERVICE_ACCOUNT في .env = مسار ملف الـ service account JSON
 * (Firebase Console → Project settings → Service accounts → Generate new private key).
 *
 * الإشعارات بتتبعت بعد ما الرد يوصل للتطبيق (register_shutdown_function)
 * عشان متأخرش المستخدم. ومحتوى الرسايل نفسه مبيتبعتش في الإشعار عشان الخصوصية.
 */

function push_to_user(int $userId, string $title, string $body, array $data = []): void
{
    static $queue = null;
    if (!fcm_config()) return;
    if ($queue === null) {
        $queue = new ArrayObject();
        register_shutdown_function(function () use ($queue) {
            if (function_exists('fastcgi_finish_request')) fastcgi_finish_request();
            foreach ($queue as [$uid, $t, $b, $d]) {
                try {
                    push_send_now($uid, $t, $b, $d);
                } catch (Throwable $e) {
                    error_log('[WANAS] push failed: ' . $e->getMessage());
                }
            }
        });
    }
    $queue->append([$userId, $title, $body, $data]);
}

function fcm_config(): ?array
{
    static $cfg = false;
    if ($cfg === false) {
        $cfg = null;
        $path = env('FCM_SERVICE_ACCOUNT');
        if ($path) {
            if (!str_starts_with($path, '/') && !preg_match('/^[A-Za-z]:[\\\\\/]/', $path)) {
                $path = dirname(__DIR__) . '/' . $path;
            }
            $json = is_file($path) ? json_decode((string)file_get_contents($path), true) : null;
            if (is_array($json) && isset($json['client_email'], $json['private_key'], $json['project_id'])) {
                $cfg = $json;
            } else {
                error_log('[WANAS] FCM_SERVICE_ACCOUNT file missing or invalid: ' . $path);
            }
        }
    }
    return $cfg;
}

function b64url(string $s): string
{
    return rtrim(strtr(base64_encode($s), '+/', '-_'), '=');
}

function fcm_access_token(): ?string
{
    $cfg = fcm_config();
    if (!$cfg) return null;

    $cache = sys_get_temp_dir() . '/wanas_fcm_' . md5($cfg['client_email']) . '.json';
    if (is_file($cache)) {
        $c = json_decode((string)file_get_contents($cache), true);
        if (is_array($c) && ($c['exp'] ?? 0) > time() + 60) return $c['token'];
    }

    $now = time();
    $tokenUri = $cfg['token_uri'] ?? 'https://oauth2.googleapis.com/token';
    $input = b64url(json_encode(['alg' => 'RS256', 'typ' => 'JWT'])) . '.' . b64url(json_encode([
        'iss'   => $cfg['client_email'],
        'scope' => 'https://www.googleapis.com/auth/firebase.messaging',
        'aud'   => $tokenUri,
        'iat'   => $now,
        'exp'   => $now + 3600,
    ]));
    if (!openssl_sign($input, $sig, $cfg['private_key'], OPENSSL_ALGO_SHA256)) {
        throw new RuntimeException('openssl_sign failed');
    }
    [$status, $res] = http_post($tokenUri, http_build_query([
        'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        'assertion'  => $input . '.' . b64url($sig),
    ]), ['Content-Type: application/x-www-form-urlencoded']);
    $data = json_decode($res, true);
    if ($status !== 200 || empty($data['access_token'])) {
        throw new RuntimeException("FCM token error $status: $res");
    }
    @file_put_contents($cache, json_encode(['token' => $data['access_token'], 'exp' => $now + (int)($data['expires_in'] ?? 3600)]));
    return $data['access_token'];
}

function push_send_now(int $userId, string $title, string $body, array $data): void
{
    $tokens = q('select token from device_tokens where user_id = ?', [$userId])->fetchAll(PDO::FETCH_COLUMN);
    if (!$tokens) return;
    $access = fcm_access_token();
    if (!$access) return;

    $url = 'https://fcm.googleapis.com/v1/projects/' . fcm_config()['project_id'] . '/messages:send';
    $data = array_map('strval', $data);
    // صوت الإشعار: "default" = صوت الموبايل، أو "notify" = صوت ونس (لازم الملف يكون في التطبيق — شوف README)
    $sound = preg_replace('/[^a-z0-9_]/', '', strtolower((string)env('PUSH_SOUND', 'default'))) ?: 'default';
    foreach ($tokens as $token) {
        $payload = ['message' => [
            'token'        => $token,
            'notification' => ['title' => $title, 'body' => $body],
            'data'         => (object)$data,
            'android'      => ['priority' => 'high', 'notification' => [
                'channel_id' => $sound === 'default' ? 'wanas_default' : 'wanas_' . $sound,
                'sound'      => $sound,
                'default_vibrate_timings' => true,
            ]],
            'apns'         => ['payload' => ['aps' => ['sound' => $sound === 'default' ? 'default' : $sound . '.caf']]],
        ]];
        [$status, $res] = http_post($url, json_encode($payload, JSON_UNESCAPED_UNICODE), [
            'Content-Type: application/json',
            'Authorization: Bearer ' . $access,
        ]);
        // التوكن اتلغى (التطبيق اتمسح مثلاً) → نشيله
        if ($status === 404 || ($status === 400 && str_contains($res, 'INVALID_ARGUMENT') && str_contains($res, 'token'))
            || str_contains($res, 'UNREGISTERED')) {
            q('delete from device_tokens where token = ?', [$token]);
        } elseif ($status >= 300) {
            error_log("[WANAS] FCM send $status: $res");
        }
    }
}

/** @return array{0:int,1:string} */
function http_post(string $url, string $body, array $headers): array
{
    $ch = curl_init($url);
    curl_setopt_array($ch, [
        CURLOPT_POST           => true,
        CURLOPT_POSTFIELDS     => $body,
        CURLOPT_HTTPHEADER     => $headers,
        CURLOPT_RETURNTRANSFER => true,
        CURLOPT_TIMEOUT        => 10,
    ]);
    $res = curl_exec($ch);
    $status = (int)curl_getinfo($ch, CURLINFO_HTTP_CODE);
    if ($res === false) $res = curl_error($ch);
    return [$status, (string)$res];
}
