<?php
declare(strict_types=1);

/**
 * فلترة الكلام في ونس:
 *  1) فلتر الشتايم (BAD_WORDS في .env) — بيخفي الكلمة بنجوم.
 *  2) كشف كلام عن إيذاء النفس — الرسالة بتتبعت عادي، بس التطبيق بيظهر زرار 🆘
 *     والإدارة والمشرفين بيوصلهم تنبيه.
 *  3) كشف التنمر — الرسالة مبتتبعتش، والمستخدم بياخد تنبيه لطيف.
 *
 * الكشف بيشتغل بقوايم كلمات (سريع ومن غير إنترنت)، ولو ANTHROPIC_API_KEY موجود
 * ومكتبة anthropic-ai/sdk متسطبة، بيتسأل Claude كمان عشان يفهم الكلام اللي
 * القوايم مش هتلقطه.
 */

/** توحيد الكتابة العربي: من غير تشكيل، أ/إ/آ = ا، ة = ه، ى = ي، والحروف المكررة حرف واحد. */
function ar_normalize(string $s): string
{
    $s = mb_strtolower($s);
    $s = preg_replace('/[\x{064B}-\x{065F}\x{0670}\x{0640}]/u', '', $s);            // تشكيل + تطويل
    $s = strtr($s, ['أ' => 'ا', 'إ' => 'ا', 'آ' => 'ا', 'ٱ' => 'ا', 'ة' => 'ه', 'ى' => 'ي', 'ؤ' => 'و', 'ئ' => 'ي']);
    $s = preg_replace('/(\p{L})\1+/u', '$1', $s);                                      // موووت → موت
    $s = preg_replace('/[^\p{L}\p{N}]+/u', ' ', $s);
    return trim(preg_replace('/\s+/u', ' ', $s));
}

// ---------------- فلتر الشتايم ----------------

function bad_words(): array
{
    static $set = null;
    if ($set === null) {
        $set = [];
        foreach (explode(',', env('BAD_WORDS', '') ?? '') as $w) {
            $n = ar_normalize($w);
            if ($n !== '') $set[$n] = true;
        }
    }
    return $set;
}

/** الكلمة شتيمة؟ بنجرب الكلمة نفسها ومن غير البادئات (و/ف/ب/ال/يا) واللواحق (ك/ه/ها/هم/كم/ي). */
function is_bad_word(string $word): bool
{
    $set = bad_words();
    if (!$set) return false;
    $w = ar_normalize($word);
    if ($w === '') return false;
    $candidates = [$w];
    foreach (['وال', 'فال', 'بال', 'ال', 'يا', 'و', 'ف', 'ب'] as $p) {
        // البادئة بحرف واحد (و/ف/ب) لازم يفضل بعدها 3 حروف، عشان "بكس" (بوكس) متتحسبش شتيمة
        $min = mb_strlen($p) === 1 ? 3 : 2;
        if (str_starts_with($w, $p) && mb_strlen($w) - mb_strlen($p) >= $min) $candidates[] = mb_substr($w, mb_strlen($p));
    }
    foreach ($candidates as $c) {
        if (isset($set[$c])) return true;
        foreach (['هم', 'كم', 'ها', 'ك', 'ه', 'ي'] as $suf) {
            if (str_ends_with($c, $suf) && mb_strlen($c) - mb_strlen($suf) >= 2 && isset($set[mb_substr($c, 0, -mb_strlen($suf))])) {
                return true;
            }
        }
    }
    return false;
}

function mask_bad_words(string $text): string
{
    if (!bad_words()) return $text;
    return preg_replace_callback('/[\p{L}\p{M}\p{N}]+/u', function ($m) {
        return is_bad_word($m[0]) ? str_repeat('*', mb_strlen($m[0])) : $m[0];
    }, $text);
}

// ---------------- كشف إيذاء النفس والتنمر ----------------

const SELF_HARM_PHRASES = [
    'نتحر', 'انتحار', 'اموت نفسي', 'هموت نفسي', 'اقتل نفسي', 'هقتل نفسي', 'بقتل نفسي',
    'عايز اموت', 'عاوز اموت', 'عايزه اموت', 'عاوزه اموت', 'نفسي اموت', 'نفسي اموت بقي', 'ياريتني اموت', 'ياريتني مت',
    'مش عايز اعيش', 'مش عاوز اعيش', 'مش عايزه اعيش', 'مش عاوزه اعيش', 'مليش نفس اعيش',
    'الحياه ملهاش لازمه', 'ملهاش لازمه الحياه', 'حياتي ملهاش لازمه', 'مفيش فايده من وجودي', 'وجودي ملوش لازمه',
    'اخلص من حياتي', 'انهي حياتي', 'هنهي حياتي', 'اخلص من نفسي', 'هخلص من نفسي',
    'اجرح نفسي', 'بجرح نفسي', 'هجرح نفسي', 'اذي نفسي', 'باذي نفسي', 'هاذي نفسي', 'ااذي نفسي',
    'اقطع شرايني', 'اقطع عروقي', 'قطعت شرايني', 'ارمي نفسي', 'هرمي نفسي', 'اشرب سم',
    'الكل هيرتاح من غيري', 'هيرتاحوا مني', 'هتوحشوني لما امشي', 'دي اخر رساله',
    'suicide', 'kill myself', 'want to die', 'end my life', 'self harm', 'cut myself',
];

const BULLYING_PHRASES = [
    'يا غبي', 'يا غبيه', 'يا حمار', 'يا حماره', 'يا حيوان', 'يا حيوانه', 'يا كلب', 'يا كلبه', 'يا خنزير',
    'يا تخين', 'يا تخينه', 'يا وحش', 'يا وحشه', 'يا فاشل', 'يا فاشله', 'يا عبيط', 'يا عبيطه', 'يا اهبل', 'يا هبله',
    'يا متخلف', 'يا متخلفه', 'يا معاق', 'يا زباله', 'يا قرف', 'يا بيئه', 'يا جربوع',
    'محدش بيحبك', 'محدش طايقك', 'انت ولا حاجه', 'انتي ولا حاجه', 'شكلك وحش', 'شكلك يقرف',
    'روح موت', 'روحي موتي', 'موت بقي', 'ياريتك تموت', 'ياريتك تموتي', 'اقتل نفسك', 'موت نفسك', 'انتحر احسن',
    'مكانك مش هنا', 'محدش عايزك', 'هفضحك', 'هضربك',
];

function phrase_hit(string $normalized, array $phrases): bool
{
    $padded = ' ' . $normalized . ' ';
    foreach ($phrases as $p) {
        $n = ar_normalize($p);
        // العبارات الإنجليزي أو اللي بكلمة واحدة بنقارنها كجزء من الكلام
        if ($n !== '' && str_contains($padded, $n)) return true;
    }
    return false;
}

/** @return array{self_harm: bool, bullying: bool, source: string} */
function detect_risk(string $text): array
{
    $n = ar_normalize($text);
    $res = [
        'self_harm' => phrase_hit($n, SELF_HARM_PHRASES),
        'bullying'  => phrase_hit($n, BULLYING_PHRASES),
        'source'    => 'keywords',
    ];
    if ($res['self_harm'] || $res['bullying']) return $res;

    $ai = ai_classify($text);
    if ($ai) {
        $res['self_harm'] = $ai['self_harm'];
        $res['bullying']  = $ai['bullying'];
        $res['source']    = 'ai';
    }
    return $res;
}

const MODERATION_PROMPT = <<<'TXT'
You are the safety classifier for WANAS, an anonymous peer-support chat app for lonely people in Egypt (ages 8-50).
Messages are usually in Egyptian Arabic, sometimes MSA, Franco-Arabic (Arabic in Latin letters/numbers) or English.

Classify the single message you receive:
- self_harm: true if the writer expresses intent, plans, or wishes to hurt or kill themselves, or strong hopelessness
  such as feeling their life is worthless or that others would be better off without them. Talking about sadness,
  loneliness, or everyday exaggerations ("هموت من الضحك", "هموت من الجوع") is NOT self_harm.
- bullying: true if the message insults, mocks appearance, humiliates, threatens, or harasses the person they are
  talking to, or encourages them to hurt themselves. Friendly teasing that is clearly mutual, or criticism of a
  situation rather than a person, is NOT bullying.

When unsure about self_harm, prefer true: a false alarm only shows the user helpline numbers.
When unsure about bullying, prefer false: a false alarm blocks the user's message.
TXT;

/** @return array{self_harm: bool, bullying: bool}|null  null لو الذكاء الاصطناعي مش متاح أو حصلت مشكلة */
function ai_classify(string $text): ?array
{
    $key = env('ANTHROPIC_API_KEY');
    if (!$key || env('AI_MODERATION', 'on') === 'off') return null;
    $autoload = dirname(__DIR__) . '/vendor/autoload.php';
    if (!is_file($autoload)) return null;
    require_once $autoload;

    try {
        $client = new \Anthropic\Client(
            apiKey: $key,
            requestOptions: ['timeout' => (float)env('AI_TIMEOUT', '8'), 'maxRetries' => 0],
        );
        $message = $client->beta->messages->create(
            model: env('AI_MODEL', 'claude-opus-5-5'),
            maxTokens: 2048,
            betas: ['server-side-fallback-2026-07-01'],
            fallbacks: 'default',
            system: MODERATION_PROMPT,
            messages: [['role' => 'user', 'content' => $text]],
            outputConfig: [
                'effort' => 'low',
                'format' => [
                    'type'   => 'json_schema',
                    'schema' => [
                        'type'                 => 'object',
                        'properties'           => [
                            'self_harm' => ['type' => 'boolean'],
                            'bullying'  => ['type' => 'boolean'],
                        ],
                        'required'             => ['self_harm', 'bullying'],
                        'additionalProperties' => false,
                    ],
                ],
            ],
        );
        if ($message->stopReason === 'refusal') return null;
        foreach ($message->content as $block) {
            if ($block->type === 'text') {
                $data = json_decode($block->text, true);
                if (is_array($data)) {
                    return ['self_harm' => (bool)($data['self_harm'] ?? false), 'bullying' => (bool)($data['bullying'] ?? false)];
                }
            }
        }
    } catch (Throwable $e) {
        error_log('[WANAS] AI moderation failed: ' . $e->getMessage());
    }
    return null;
}

/**
 * بيتنادى قبل حفظ أي رسالة.
 * التنمر → بيرفض الرسالة. إيذاء النفس → بيسجل تنبيه وبيرجع true عشان التطبيق يظهر 🆘.
 */
function moderate_message(array $u, string $text, string $place): bool
{
    $r = detect_risk($text);
    if ($r['bullying']) {
        q('insert into safety_flags (user_id, kind, source, place, body) values (?, ?, ?, ?, ?)',
          [$u['id'], 'bullying', $r['source'], $place, mb_substr($text, 0, 1000)]);
        fail(422, 'الكلام ده ممكن يجرح حد 💔 ونس مكان آمن للكل… جرب تقولها بطريقة ألطف.');
    }
    if ($r['self_harm']) {
        q('insert into safety_flags (user_id, kind, source, place, body) values (?, ?, ?, ?, ?)',
          [$u['id'], 'self_harm', $r['source'], $place, mb_substr($text, 0, 1000)]);
        $staff = q("select id from users where role in ('admin','moderator') and is_banned = false")->fetchAll(PDO::FETCH_COLUMN);
        foreach ($staff as $sid) {
            push_to_user((int)$sid, '🆘 تنبيه أمان', 'في حد كتب كلام عن إيذاء نفسه، افتح لوحة التحكم', ['type' => 'safety_flag']);
        }
        return true;
    }
    return false;
}
