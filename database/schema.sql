-- =========================================================
--  WANAS (ونس) — Supabase / PostgreSQL schema
--  شغّل الملف ده من Supabase Dashboard → SQL Editor
-- =========================================================

create table if not exists users (
  id            bigserial primary key,
  nickname      text not null unique,             -- اسم مستعار فقط، مفيش اسم حقيقي
  password_hash text not null,
  birth_year    int  not null,
  age_group     text not null check (age_group in ('kids','teens','adults')),
  avatar        text not null default '🌙',
  avatar_color  text not null default '#6556A8',
  bio           text default '',
  role          text not null default 'user' check (role in ('user','doctor','admin')),
  is_banned     boolean not null default false,
  created_at    timestamptz not null default now(),
  last_seen     timestamptz not null default now()
);

create table if not exists sessions (
  token_hash text primary key,
  user_id    bigint not null references users(id) on delete cascade,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '60 days'
);

-- أسباب الوحدة
create table if not exists reasons (
  id       serial primary key,
  key      text not null unique,
  title_ar text not null,
  icon     text not null
);

create table if not exists user_reasons (
  user_id   bigint not null references users(id) on delete cascade,
  reason_id int    not null references reasons(id) on delete cascade,
  primary key (user_id, reason_id)
);

-- غرف جماعية (دواير) حسب السبب والفئة العمرية
create table if not exists rooms (
  id          bigserial primary key,
  reason_id   int references reasons(id) on delete set null,
  title       text not null,
  description text default '',
  age_group   text not null check (age_group in ('kids','teens','adults')),
  created_at  timestamptz not null default now()
);

create table if not exists room_messages (
  id         bigserial primary key,
  room_id    bigint not null references rooms(id) on delete cascade,
  user_id    bigint not null references users(id) on delete cascade,
  body       text not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_room_messages_room on room_messages(room_id, id);

-- محادثات خاصة 1:1 (بين مستخدمين أو مستخدم ودكتور)
create table if not exists conversations (
  id         bigserial primary key,
  user_a     bigint not null references users(id) on delete cascade,
  user_b     bigint not null references users(id) on delete cascade,
  is_doctor  boolean not null default false,
  created_at timestamptz not null default now(),
  unique (user_a, user_b)
);

create table if not exists messages (
  id              bigserial primary key,
  conversation_id bigint not null references conversations(id) on delete cascade,
  sender_id       bigint not null references users(id) on delete cascade,
  body            text not null,
  created_at      timestamptz not null default now(),
  read_at         timestamptz
);
create index if not exists idx_messages_conv on messages(conversation_id, id);

-- طابور "دوّرلي على حد"
create table if not exists match_queue (
  user_id    bigint primary key references users(id) on delete cascade,
  created_at timestamptz not null default now()
);

-- المقولات
create table if not exists quotes (
  id       serial primary key,
  body     text not null,
  author   text default 'ونس',
  category text not null default 'general'
);

-- الخروجات / الاتفاقات
create table if not exists meetups (
  id          bigserial primary key,
  creator_id  bigint not null references users(id) on delete cascade,
  title       text not null,
  description text default '',
  place       text not null,
  city        text not null,
  meet_at     timestamptz not null,
  max_people  int not null default 6 check (max_people between 2 and 30),
  age_group   text not null,
  created_at  timestamptz not null default now()
);

create table if not exists meetup_members (
  meetup_id bigint not null references meetups(id) on delete cascade,
  user_id   bigint not null references users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (meetup_id, user_id)
);

-- الأطباء النفسيين
create table if not exists doctor_profiles (
  user_id   bigint primary key references users(id) on delete cascade,
  full_name text not null,
  specialty text not null,
  bio       text default '',
  available boolean not null default true
);

-- البلاغات والحظر
create table if not exists reports (
  id               bigserial primary key,
  reporter_id      bigint not null references users(id) on delete cascade,
  reported_user_id bigint not null references users(id) on delete cascade,
  context          text default '',
  reason           text not null,
  status           text not null default 'open',
  created_at       timestamptz not null default now()
);

create table if not exists blocks (
  blocker_id bigint not null references users(id) on delete cascade,
  blocked_id bigint not null references users(id) on delete cascade,
  primary key (blocker_id, blocked_id)
);

-- متابعة المزاج اليومي
create table if not exists moods (
  id         bigserial primary key,
  user_id    bigint not null references users(id) on delete cascade,
  mood       int not null check (mood between 1 and 5),
  note       text default '',
  created_at timestamptz not null default now()
);

-- الـ API بيتصل كـ postgres مباشرة، فنقفل الوصول العام من Supabase REST
alter table users            enable row level security;
alter table sessions         enable row level security;
alter table reasons          enable row level security;
alter table user_reasons     enable row level security;
alter table rooms            enable row level security;
alter table room_messages    enable row level security;
alter table conversations    enable row level security;
alter table messages         enable row level security;
alter table match_queue      enable row level security;
alter table quotes           enable row level security;
alter table meetups          enable row level security;
alter table meetup_members   enable row level security;
alter table doctor_profiles  enable row level security;
alter table reports          enable row level security;
alter table blocks           enable row level security;
alter table moods            enable row level security;

-- =========================================================
--  بيانات أولية
-- =========================================================
insert into reasons (key, title_ar, icon) values
  ('loss',       'فقدت حد غالي',             '🕊️'),
  ('abroad',     'غربة وبعد عن الأهل',        '✈️'),
  ('family',     'مشاكل في البيت',            '🏠'),
  ('study',      'ضغط دراسة وامتحانات',       '📚'),
  ('work',       'ضغط شغل',                   '💼'),
  ('friends',    'مليش صحاب / اتخذلت منهم',   '🤝'),
  ('breakup',    'انفصال أو علاقة انتهت',      '💔'),
  ('bullying',   'تنمر',                       '🛡️'),
  ('anxiety',    'قلق وتفكير كتير',            '🌀'),
  ('nobody',     'محدش فاهمني',               '🫥')
on conflict (key) do nothing;

-- غرفة لكل سبب لكل فئة عمرية (الأطفال مع الأطفال، والكبار مع الكبار)
insert into rooms (reason_id, title, description, age_group)
select r.id, r.icon || ' ' || r.title_ar,
       'دايرة لناس عدّت بنفس اللي انت فيه. اتكلم براحتك، محدش يعرفك.', g.age_group
from reasons r
cross join (values ('kids'),('teens'),('adults')) as g(age_group)
where not exists (select 1 from rooms x where x.reason_id = r.id and x.age_group = g.age_group);

insert into quotes (body, author, category)
select * from (values
  ('الوجع مش مسؤولية الموجوع لوحده.', 'ونس', 'support'),
  ('الوحدة مش عيب… العيب إنك تفضل لوحدك.', 'ونس', 'support'),
  ('إنت مش لوحدك، حتى لو حاسس كده دلوقتي.', 'ونس', 'support'),
  ('مش لازم تكون قوي طول الوقت، كفاية إنك بتحاول.', 'ونس', 'support'),
  ('اللي بيسمعك من غير ما يحكم عليك، كنز.', 'ونس', 'support'),
  ('كل يوم صعب بيعدّي، بيعلّمك إنك أقوى مما كنت فاكر.', 'ونس', 'hope'),
  ('الشمس بتطلع كل يوم، حتى بعد أطول ليلة.', 'ونس', 'hope'),
  ('خطوة صغيرة النهارده أحسن من مفيش.', 'ونس', 'hope'),
  ('الكلام مش ضعف، الكلام أول طريق الراحة.', 'ونس', 'support'),
  ('اطلب المساعدة… ده شجاعة مش عيب.', 'ونس', 'support')
) v(body, author, category)
where not exists (select 1 from quotes);

-- 3 قرارات أوعى تاخدها
insert into quotes (body, author, category)
select * from (values
  ('أوعى تاخد قرار وإنت متعصب… الغضب بيعمي، وبتندم على كلام ما يرجعش. استنى لما تهدى، خد نفس، وبعدها قرر.', '٣ قرارات أوعى تاخدها', 'decisions'),
  ('أوعى تاخد قرار وإنت حزين… الحزن بيخليك تشوف كل حاجة سودة ومفيش أمل. الحزن مؤقت لكن القرار ممكن يفضل.', '٣ قرارات أوعى تاخدها', 'decisions'),
  ('أوعى تاخد قرار وإنت فرحان أوي… الفرحة بتخليك توعد بحاجات أكبر منك. استنى لما الحماس يهدى وفكّر بعقلك.', '٣ قرارات أوعى تاخدها', 'decisions')
) v(body, author, category)
where not exists (select 1 from quotes where category = 'decisions');

-- =========================================================
--  الإضافات الجديدة (آمن تشغيلها أكتر من مرة على قاعدة موجودة)
-- =========================================================

-- أدوار: مشرف لدواير الأطفال
alter table users drop constraint if exists users_role_check;
alter table users add constraint users_role_check check (role in ('user','doctor','moderator','admin'));

-- موافقة ولي الأمر (للأطفال 8-12)
alter table users add column if not exists parent_consent boolean not null default true;
alter table users add column if not exists consent_code   text unique;
alter table users add column if not exists consent_by     text;
alter table users add column if not exists consent_at     timestamptz;
alter table users add column if not exists muted_until    timestamptz;
-- الأطفال الموجودين قبل الميزة دي لازم ياخدوا موافقة برضه
update users set parent_consent = false,
                 consent_code = coalesce(consent_code, substr(md5(random()::text || id::text), 1, 8))
 where age_group = 'kids' and consent_at is null and parent_consent = true;

-- إشعارات Firebase
create table if not exists device_tokens (
  token      text primary key,
  user_id    bigint not null references users(id) on delete cascade,
  platform   text default '',
  updated_at timestamptz not null default now()
);
create index if not exists idx_device_tokens_user on device_tokens(user_id);

-- رسايل صوتية
alter table messages add column if not exists kind       text not null default 'text';
alter table messages add column if not exists media_path text;
alter table messages add column if not exists duration   int;

-- كشف الكلام الخطير (إيذاء النفس / التنمر)
create table if not exists safety_flags (
  id         bigserial primary key,
  user_id    bigint not null references users(id) on delete cascade,
  kind       text not null check (kind in ('self_harm','bullying')),
  source     text not null default 'keywords',   -- keywords | ai
  place      text not null default '',           -- room:5 / conversation:12
  body       text not null,
  status     text not null default 'open',       -- open | handled
  created_at timestamptz not null default now()
);
create index if not exists idx_safety_flags_status on safety_flags(status, created_at desc);

-- البلاغات: مين راجعها
alter table reports add column if not exists handled_by bigint references users(id) on delete set null;
alter table reports add column if not exists handled_at timestamptz;

-- حجز جلسات مع الدكاترة
alter table doctor_profiles add column if not exists session_price  int not null default 0;   -- بالجنيه، 0 = مجاني
alter table doctor_profiles add column if not exists session_minutes int not null default 45;

create table if not exists doctor_slots (
  id         bigserial primary key,
  doctor_id  bigint not null references users(id) on delete cascade,
  starts_at  timestamptz not null,
  created_at timestamptz not null default now(),
  unique (doctor_id, starts_at)
);

create table if not exists bookings (
  id             bigserial primary key,
  slot_id        bigint not null unique references doctor_slots(id) on delete cascade,
  user_id        bigint not null references users(id) on delete cascade,
  doctor_id      bigint not null references users(id) on delete cascade,
  price          int not null default 0,
  status         text not null default 'confirmed'
                 check (status in ('awaiting_payment','confirmed','cancelled','done')),
  payment_ref    text default '',
  note           text default '',
  created_at     timestamptz not null default now()
);
create index if not exists idx_bookings_user on bookings(user_id);
create index if not exists idx_bookings_doctor on bookings(doctor_id);
alter table bookings add column if not exists reminded boolean not null default false;

-- تحديات يومية
create table if not exists challenges (
  id    serial primary key,
  body  text not null unique,
  icon  text not null default '✨'
);
create table if not exists challenge_done (
  user_id      bigint not null references users(id) on delete cascade,
  challenge_id int not null references challenges(id) on delete cascade,
  day          date not null default current_date,
  primary key (user_id, day)
);

-- "شكراً إنك سمعتني"
create table if not exists thanks (
  from_user  bigint not null references users(id) on delete cascade,
  to_user    bigint not null references users(id) on delete cascade,
  conversation_id bigint references conversations(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (from_user, to_user)
);
create index if not exists idx_thanks_to on thanks(to_user);

alter table device_tokens  enable row level security;
alter table safety_flags   enable row level security;
alter table doctor_slots   enable row level security;
alter table bookings       enable row level security;
alter table challenges     enable row level security;
alter table challenge_done enable row level security;
alter table thanks         enable row level security;

insert into challenges (body, icon) values
  ('كلّم حد بتحبه النهارده، ولو رسالة صغيرة', '📞'),
  ('اخرج اتمشى 10 دقايق', '🚶'),
  ('اشرب 8 كوبايات مية', '💧'),
  ('اكتب 3 حاجات حلوة حصلت النهارده', '📝'),
  ('قول لحد كلمة حلوة من قلبك', '💬'),
  ('اعمل تمرين التنفس مرتين', '🌬️'),
  ('نام بدري ساعة عن عادتك', '🌙'),
  ('ابعد عن الموبايل نص ساعة', '📵'),
  ('اسمع أغنية بتحبها وركز فيها', '🎵'),
  ('رتّب حاجة صغيرة في أوضتك', '🧺'),
  ('اقعد في الشمس 10 دقايق', '☀️'),
  ('اسأل حد في الدايرة: عامل إيه النهارده؟', '🤝'),
  ('اعمل حاجة لطيفة لنفسك', '🎁'),
  ('اتعلم حاجة جديدة صغيرة', '💡')
on conflict (body) do nothing;

-- =========================================================
--  المرحلة التانية: مميزات "مش لوحدك" + دعم نفسي + أمان + انتشار
--  (آمن تشغيلها أكتر من مرة)
-- =========================================================

-- ---------- إعدادات المستخدم الجديدة ----------
alter table users add column if not exists dialect       text not null default 'eg';      -- eg | gulf | levant | en
alter table users add column if not exists is_trusted    boolean not null default false;  -- "الونيس الموثوق"
alter table users add column if not exists is_plus       boolean not null default false;  -- ونس+
alter table users add column if not exists plus_until    timestamptz;
alter table users add column if not exists on_duty_until timestamptz;                     -- مناوبة ليلية للمشرفين

-- نوع المحادثة: match | doctor | listener (ونيس موثوق) | duty (مشرف مناوب)
alter table conversations add column if not exists kind text not null default 'match';
update conversations set kind = 'doctor' where is_doctor = true and kind = 'match';

-- نوع الدايرة: reason | hour (ساعة ونس) | dialect (لهجة/لغة)
alter table rooms add column if not exists kind    text not null default 'reason';
alter table rooms add column if not exists dialect text;

-- ================= 1) حاجات تخلي الناس تحس إنها مش لوحدها =================

-- "أنا كمان 🤍"
create table if not exists metoo_posts (
  id         bigserial primary key,
  user_id    bigint not null references users(id) on delete cascade,
  body       text not null,
  age_group  text not null,
  hidden     boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists idx_metoo_feed on metoo_posts(age_group, id desc) where hidden = false;

create table if not exists metoo_reactions (
  post_id    bigint not null references metoo_posts(id) on delete cascade,
  user_id    bigint not null references users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);

create table if not exists metoo_reports (
  post_id bigint not null references metoo_posts(id) on delete cascade,
  user_id bigint not null references users(id) on delete cascade,
  primary key (post_id, user_id)
);

-- رسالة لحد غريب مزاجه وحش النهارده
create table if not exists kind_letters (
  id           bigserial primary key,
  sender_id    bigint not null references users(id) on delete cascade,
  body         text not null,
  age_group    text not null,
  recipient_id bigint references users(id) on delete set null,
  delivered_at timestamptz,
  felt_at      timestamptz,            -- المستلم داس "وصلتني 🤍"
  hidden       boolean not null default false,
  created_at   timestamptz not null default now()
);
create index if not exists idx_kind_letters_pending on kind_letters(age_group, id) where recipient_id is null and hidden = false;
create index if not exists idx_kind_letters_recipient on kind_letters(recipient_id);

-- رسالة لنفسك بعد شهر
create table if not exists future_letters (
  id         bigserial primary key,
  user_id    bigint not null references users(id) on delete cascade,
  body       text not null,
  mood       int check (mood between 1 and 5),
  deliver_at timestamptz not null,
  opened_at  timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists idx_future_letters_user on future_letters(user_id, deliver_at);

-- قصص نجاة (بعد مراجعة الإدارة)
create table if not exists stories (
  id            bigserial primary key,
  user_id       bigint not null references users(id) on delete cascade,
  title         text not null,
  body          text not null,
  age_group     text not null,
  show_nickname boolean not null default false,
  status        text not null default 'pending' check (status in ('pending','approved','rejected')),
  reviewed_by   bigint references users(id) on delete set null,
  reviewed_at   timestamptz,
  created_at    timestamptz not null default now()
);
create index if not exists idx_stories_status on stories(status, age_group, id desc);

-- التحدي الأسبوعي الجماعي
create table if not exists weekly_challenges (
  id     serial primary key,
  prompt text not null unique,
  icon   text not null default '📸'
);

create table if not exists weekly_entries (
  id           bigserial primary key,
  user_id      bigint not null references users(id) on delete cascade,
  challenge_id int not null references weekly_challenges(id) on delete cascade,
  week_start   date not null,
  age_group    text not null,
  body         text not null default '',
  photo_path   text,
  status       text not null default 'visible' check (status in ('visible','pending','hidden')),
  created_at   timestamptz not null default now()
);
create index if not exists idx_weekly_entries_week on weekly_entries(week_start, age_group, id desc);

create table if not exists weekly_hearts (
  entry_id bigint not null references weekly_entries(id) on delete cascade,
  user_id  bigint not null references users(id) on delete cascade,
  primary key (entry_id, user_id)
);

create table if not exists weekly_reports (
  entry_id bigint not null references weekly_entries(id) on delete cascade,
  user_id  bigint not null references users(id) on delete cascade,
  primary key (entry_id, user_id)
);

-- ================= 2) دعم نفسي أعمق =================

-- نتايج الاختبارات (UCLA-3 للوحدة، GAD-7 للقلق) — مش تشخيص
create table if not exists assessments (
  id         bigserial primary key,
  user_id    bigint not null references users(id) on delete cascade,
  kind       text not null check (kind in ('ucla3','gad7')),
  score      int not null,
  level      text not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_assessments_user on assessments(user_id, created_at desc);

-- مكتبة المحتوى: مقالات، فيديوهات، صوتيات
create table if not exists content_items (
  id         serial primary key,
  kind       text not null default 'article' check (kind in ('article','video','audio')),
  topic      text not null default 'loneliness',   -- loneliness | anxiety | friends | sleep
  title      text not null unique,
  summary    text not null default '',
  body       text not null default '',
  url        text,
  minutes    int not null default 3,
  lang       text not null default 'ar',
  created_at timestamptz not null default now()
);

-- ================= 3) أمان وثقة =================

-- طلبات "الونيس الموثوق"
create table if not exists trusted_applications (
  user_id     bigint primary key references users(id) on delete cascade,
  quiz_score  int not null,
  status      text not null default 'pending' check (status in ('pending','approved','rejected')),
  reviewed_by bigint references users(id) on delete set null,
  created_at  timestamptz not null default now()
);

-- مستخدم جديد طالب ونيس موثوق يسمعه
create table if not exists listener_requests (
  user_id         bigint primary key references users(id) on delete cascade,
  age_group       text not null,
  note            text not null default '',
  status          text not null default 'open' check (status in ('open','accepted')),
  conversation_id bigint references conversations(id) on delete set null,
  created_at      timestamptz not null default now()
);

-- ================= 4) نمو وانتشار واستمرارية =================

-- شراكات: كافيهات بخصم، جامعات، مدارس، جمعيات صحة نفسية
create table if not exists partners (
  id          serial primary key,
  kind        text not null check (kind in ('cafe','university','school','ngo')),
  name        text not null unique,
  city        text not null default '',
  description text not null default '',
  perk        text not null default '',      -- الخصم أو الخدمة
  code        text,                          -- كود الخصم
  url         text,
  adults_only boolean not null default false,
  active      boolean not null default true
);

-- طلبات ونس+ والتبرعات (التأكيد يدوي من الإدارة بعد التحويل)
create table if not exists plus_requests (
  id          bigserial primary key,
  user_id     bigint not null references users(id) on delete cascade,
  kind        text not null check (kind in ('plus','donation')),
  amount      int not null default 0,
  payment_ref text not null,
  status      text not null default 'pending' check (status in ('pending','approved','rejected')),
  reviewed_by bigint references users(id) on delete set null,
  created_at  timestamptz not null default now()
);

alter table metoo_posts          enable row level security;
alter table metoo_reactions      enable row level security;
alter table metoo_reports        enable row level security;
alter table kind_letters         enable row level security;
alter table future_letters       enable row level security;
alter table stories              enable row level security;
alter table weekly_challenges    enable row level security;
alter table weekly_entries       enable row level security;
alter table weekly_hearts        enable row level security;
alter table weekly_reports       enable row level security;
alter table assessments          enable row level security;
alter table content_items        enable row level security;
alter table trusted_applications enable row level security;
alter table listener_requests    enable row level security;
alter table partners             enable row level security;
alter table plus_requests        enable row level security;

-- ---------- بيانات أولية ----------

-- "ساعة ونس": دايرة لكل فئة عمرية مفتوحة في ميعاد ثابت كل يوم
insert into rooms (reason_id, title, description, age_group, kind)
select null, '🕙 ساعة ونس', 'كل يوم في نفس الميعاد، الكل بيدخل يتكلم مع بعض. تعالى ونّسنا.', g.age_group, 'hour'
from (values ('kids'),('teens'),('adults')) as g(age_group)
where not exists (select 1 from rooms x where x.kind = 'hour' and x.age_group = g.age_group);

-- دواير اللهجات واللغات (للمغتربين بالذات)
insert into rooms (reason_id, title, description, age_group, kind, dialect)
select null, d.title, d.descr, g.age_group, 'dialect', d.dialect
from (values
  ('gulf',   '🌴 دايرة أهل الخليج', 'سوالف ونس بلهجتنا، للي بعيد عن ديرته أو قريب.'),
  ('levant', '🌿 دايرة أهل الشام',  'احكي براحتك بلهجتك، كلنا هون لبعض.'),
  ('en',     '🌍 English circle',   'For anyone who feels at home in English. You are not alone.')
) as d(dialect, title, descr)
cross join (values ('teens'),('adults')) as g(age_group)
where not exists (select 1 from rooms x where x.kind = 'dialect' and x.dialect = d.dialect and x.age_group = g.age_group);

insert into weekly_challenges (prompt, icon) values
  ('صوّر حاجة حلوة شفتها النهارده', '📸'),
  ('شاركنا أغنية بتطبطب عليك وليه', '🎵'),
  ('اكتب حاجة صغيرة حد عملها وفرّحتك', '🤍'),
  ('صوّر السما من عندك', '☁️'),
  ('شاركنا أكلة بتحبها وبتفكرك بحد', '🍲'),
  ('اكتب نصيحة لحد لسه بادئ رحلته مع الوحدة', '🧭'),
  ('صوّر ركن بتحب تقعد فيه', '🪴'),
  ('اكتب 3 حاجات ممتن ليها الأسبوع ده', '🌻')
on conflict (prompt) do nothing;

insert into content_items (kind, topic, title, summary, body, minutes) values
  ('article', 'loneliness', 'الوحدة مش عيب… إزاي تفهمها؟',
   'الوحدة إحساس طبيعي بيعدي على كل الناس، والمهم نفهم هو بيقولنا إيه.',
   E'الوحدة مش معناها إن مفيش حد حواليك، معناها إنك حاسس إن محدش قريب منك بجد.\n\nالإحساس ده زي الجوع: إشارة إنك محتاج تواصل. مش ضعف ومش عيب.\n\nحاجات بتساعد:\n• سمّي الإحساس: "أنا حاسس بالوحدة دلوقتي" بيخفف حدته.\n• ابدأ بخطوة صغيرة: رسالة لحد قديم، أو كلمة في دايرة.\n• افتكر إن الإحساس مؤقت، حتى لو طوّل.\n• اعمل حاجة بإيدك: مشي، طبخ، رسم.\n\nولو الإحساس طوّل أكتر من أسبوعين وأثّر على نومك وأكلك، اتكلم مع متخصص.', 4),
  ('article', 'loneliness', 'ليه بحس بالوحدة وأنا وسط الناس؟',
   'ممكن تكون وسط عيلتك وصحابك وبرضه حاسس إنك لوحدك… وده له تفسير.',
   E'الوحدة وسط الناس بتحصل لما العلاقات تبقى سطحية، أو لما تحس إنك لازم تمثّل قدامهم.\n\nجرّب:\n• اختار شخص واحد وقوله حاجة حقيقية عنك، ولو صغيرة.\n• اسأل أسئلة أعمق من "عامل إيه".\n• مش لازم تكون قريب من كل الناس، كفاية واحد أو اتنين.\n\nالقرب بييجي بالتدريج، وبيبدأ بإنك تسمح لحد يشوفك على حقيقتك.', 3),
  ('article', 'anxiety', 'لما القلق يهجم فجأة: خطوات سريعة',
   'تمرين 5-4-3-2-1 وحاجات تانية بترجعك للحظة الحالية.',
   E'لما القلق يزيد، عقلك بيسافر للمستقبل. رجّعه للحظة دي:\n\n5 حاجات شايفها\n4 حاجات تقدر تلمسها\n3 أصوات سامعها\n2 روايح\n1 طعم\n\nوبعدها خد نفس: 4 ثواني شهيق، 4 اكتم، 4 زفير. كرر 4 مرات.\n\nافتكر: نوبة القلق مهما كانت صعبة، بتعدي.', 3),
  ('article', 'anxiety', 'التفكير الكتير بالليل',
   'ليه الأفكار بتزيد قبل النوم، وإزاي تهديها.',
   E'بالليل الدنيا بتهدى، فالأفكار بتعلى صوتها.\n\n• اكتب اللي في دماغك على ورقة قبل النوم بنص ساعة.\n• حدد "وقت للقلق" بالنهار، 15 دقيقة بس.\n• بعّد الموبايل قبل النوم بنص ساعة.\n• اسمع صوت هادي زي المطر أو البحر من "أصوات هادية" في ونس.\n\nولو مش جايلك نوم بعد 20 دقيقة، قوم اعمل حاجة هادية وارجع تاني.', 3),
  ('article', 'friends', 'إزاي تكوّن صحاب وانت كبير؟',
   'تكوين صحاب بعد المدرسة والجامعة صعب… بس مش مستحيل.',
   E'الصحوبية محتاجة 3 حاجات: تكرار، وقرب، ومشاركة.\n\n• التكرار: نفس المكان ونفس الناس أكتر من مرة (جيم، كورس، تطوع).\n• القرب: ابدأ إنت بالسؤال والاهتمام.\n• المشاركة: احكي حاجة عنك، فالتاني يحس بالأمان ويحكي.\n\nالصحوبية بتحتاج وقت كتير مع بعض قبل ما تبقى قريبة، فمتستعجلش.', 4),
  ('article', 'friends', 'مش عارف أبدأ كلام مع حد',
   'جمل بسيطة تكسر بيها الصمت من غير إحراج.',
   E'الناس كلها بتتكسف تبدأ، فإنك تبدأ ده كرم منك.\n\nجمل بسيطة:\n• "أنا كمان حسيت كده قبل كده…"\n• "إيه أكتر حاجة بتهوّن عليك يومك؟"\n• "عجبني اللي كتبته، ممكن تحكي أكتر؟"\n\nولو الكلام ما كملش، مش ذنبك. جرّب تاني مع حد تاني.', 2),
  ('article', 'sleep', 'نوم أهدى للي بيسهر لوحده',
   'عادات بسيطة بتحسن النوم وبتقلل الإحساس بالوحدة بالليل.',
   E'• نام واصحى في نفس الميعاد تقريباً كل يوم.\n• قلل الكافيين بعد العصر.\n• خلي النور خفيف قبل النوم بساعة.\n• جرّب "تأمل قبل النوم" والأصوات الهادية في ونس.\n• لو الليل تقيل عليك، ساعة ونس والدواير موجودين.', 3)
on conflict (title) do nothing;

-- أمثلة للشراكات — امسحها وحط الشركاء الحقيقيين
insert into partners (kind, name, city, description, perk, code, adults_only) values
  ('ngo',  'مثال: جمعية صحة نفسية', 'القاهرة', 'جلسات دعم جماعي مجانية كل أسبوع.', 'أول جلسة مجانية لمستخدمي ونس', null, false),
  ('cafe', 'مثال: كافيه هادي',      'القاهرة', 'مكان عام هادي ومناسب لخروجات ونس.', 'خصم 15% لمستخدمي ونس', 'WANAS15', true)
on conflict (name) do nothing;

-- =========================================================
--  الأمان: Rate limiting + Captcha  (آمن تشغيله أكتر من مرة)
-- =========================================================
-- كل محاولة بتتسجل بـ HMAC للمفتاح (IP/اسم) — مش بنخزن IPs خام
create table if not exists rate_limits (
  id         bigserial primary key,
  key        text not null,
  created_at timestamptz not null default now()
);
create index if not exists idx_rate_limits_key on rate_limits(key, created_at);

-- captcha بتتستخدم مرة واحدة وبتنتهي بعد 5 دقايق
create table if not exists captchas (
  id          text primary key,
  answer_hash text not null,
  expires_at  timestamptz not null
);
create index if not exists idx_captchas_exp on captchas(expires_at);

alter table rate_limits enable row level security;
alter table captchas    enable row level security;

-- =========================================================
--  إيميل حسابات الإدارة (آمن تشغيله أكتر من مرة)
--  المستخدمين العاديين مالهمش إيميل — ونس بيفضل بأسماء مستعارة.
--  الأدمن يقدر يدخل لوحة التحكم بالإيميل أو بالاسم المستعار.
--  اعمل/حدّث حساب الأدمن بـ:  php tools/create_admin.php ai3048192@gmail.com
-- =========================================================
alter table users add column if not exists email text;
create unique index if not exists idx_users_email on users (lower(email)) where email is not null;
