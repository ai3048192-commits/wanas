// لوحة تحكم ونس — كل النصوص اللي جاية من المستخدمين بتتحط بـ textContent (مفيش innerHTML لبيانات المستخدمين)
'use strict';

const API = location.pathname.replace(/\/admin\/?.*$/, '');
let token = sessionStorage.getItem('wanas_admin_token');
let captchaId = null;

// ---------- helpers ----------
function el(tag, attrs = {}, ...children) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (k === 'class') e.className = v;
    else if (k.startsWith('on')) e.addEventListener(k.slice(2), v);
    else if (v !== null && v !== undefined && v !== false) e.setAttribute(k, v === true ? '' : v);
  }
  for (const c of children.flat()) {
    if (c === null || c === undefined || c === false) continue;
    e.append(c instanceof Node ? c : document.createTextNode(String(c)));
  }
  return e;
}

function toast(msg) {
  const t = document.getElementById('toast');
  t.textContent = msg;
  t.style.display = 'block';
  clearTimeout(toast._t);
  toast._t = setTimeout(() => (t.style.display = 'none'), 3000);
}

async function api(method, path, body) {
  const res = await fetch(API + path, {
    method,
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  let data = null;
  try { data = await res.json(); } catch (_) {}
  if (res.status === 401 || (res.status === 403 && (path.startsWith('/admin') || path.startsWith('/staff')))) {
    if (path !== '/auth/login') { logout(); }
  }
  if (!res.ok) {
    const err = new Error((data && data.error) || 'حصلت مشكلة');
    err.code = data && data.code;
    throw err;
  }
  return data;
}

const fmt = (d) => (d ? new Date(d).toLocaleString('ar-EG', { dateStyle: 'medium', timeStyle: 'short' }) : '—');
const groupName = { kids: 'أطفال', teens: 'شباب', adults: 'كبار' };
const roleName = { user: 'مستخدم', doctor: 'دكتور', moderator: 'مشرف', admin: 'أدمن' };
const STAFF = ['admin', 'moderator'];
let role = null;
const isAdmin = () => role === 'admin';

// ---------- صوت الإشعارات (من غير ملفات — بيتولد بالمتصفح) ----------
const Sound = {
  ctx: null,
  on: localStorage.getItem('wanas_admin_sound') !== 'off',
  unlock() {
    try {
      this.ctx = this.ctx || new (window.AudioContext || window.webkitAudioContext)();
      if (this.ctx.state === 'suspended') this.ctx.resume();
    } catch (_) {}
    if ('Notification' in window && Notification.permission === 'default') Notification.requestPermission().catch(() => {});
  },
  // urgent = رنة أعلى ومكررة (إيذاء نفس)
  play(urgent = false) {
    if (!this.on || !this.ctx) return;
    const notes = urgent ? [988, 1319, 988, 1319, 988, 1319] : [880, 1319];
    const gap = urgent ? 0.16 : 0.13;
    const t0 = this.ctx.currentTime + 0.02;
    notes.forEach((f, i) => {
      const o = this.ctx.createOscillator();
      const g = this.ctx.createGain();
      o.type = 'sine';
      o.frequency.value = f;
      const t = t0 + i * gap;
      g.gain.setValueAtTime(0, t);
      g.gain.linearRampToValueAtTime(urgent ? 0.35 : 0.25, t + 0.01);
      g.gain.exponentialRampToValueAtTime(0.0001, t + 0.6);
      o.connect(g).connect(this.ctx.destination);
      o.start(t);
      o.stop(t + 0.65);
    });
  },
  toggle() {
    this.on = !this.on;
    localStorage.setItem('wanas_admin_sound', this.on ? 'on' : 'off');
    this.unlock();
    this.paint();
    if (this.on) this.play();
  },
  paint() {
    const b = document.getElementById('soundBtn');
    b.textContent = this.on ? '🔔' : '🔕';
    b.title = this.on ? 'الصوت شغال — دوس عشان تقفله' : 'الصوت مقفول — دوس عشان تشغله';
  },
};
document.addEventListener('click', () => Sound.unlock(), { once: true });
document.getElementById('soundBtn').addEventListener('click', (e) => { e.stopPropagation(); Sound.toggle(); });

function notify(title, body, urgent) {
  Sound.play(urgent);
  if ('Notification' in window && Notification.permission === 'granted' && document.hidden) {
    try { new Notification(title, { body, tag: 'wanas-admin', renotify: true }); } catch (_) {}
  }
  if (document.hidden) {
    const base = 'ونس — لوحة التحكم';
    document.title = '🔴 ' + title;
    const back = () => { document.title = base; document.removeEventListener('visibilitychange', back); };
    document.addEventListener('visibilitychange', back);
  }
  toast(title + (body ? ' — ' + body : ''));
}

function action(label, cls, fn, confirmText) {
  return el('button', {
    class: 'act ' + cls,
    onclick: async (e) => {
      if (confirmText && !confirm(confirmText)) return;
      e.target.disabled = true;
      try { await fn(); toast('تم ✅'); render(); } catch (err) { toast(err.message); e.target.disabled = false; }
    },
  }, label);
}

function table(headers, rows) {
  if (!rows.length) return el('p', { class: 'muted' }, 'مفيش حاجة هنا 🎉');
  return el('table', {}, el('thead', {}, el('tr', {}, headers.map((h) => el('th', {}, h)))), el('tbody', {}, rows));
}

// ---------- auth ----------
async function loadCaptcha() {
  const box = document.getElementById('captchaBox');
  try {
    const c = await api('GET', '/captcha');
    captchaId = c.captcha_id;
    box.replaceChildren(
      el('img', { src: c.image, alt: 'captcha', style: 'border-radius:10px;cursor:pointer', title: 'صورة تانية', onclick: loadCaptcha }),
      el('input', { name: 'captcha_answer', placeholder: 'الحروف اللي في الصورة', required: true, autocomplete: 'off' }),
    );
  } catch (_) {
    captchaId = null;
    box.replaceChildren(); // الـ captcha مقفولة
  }
}

function showLogin() {
  document.getElementById('app').hidden = true;
  const login = document.getElementById('login');
  login.hidden = false;
  const form = document.getElementById('loginForm');
  if (!document.getElementById('captchaBox')) {
    form.insertBefore(el('div', { id: 'captchaBox' }), form.lastElementChild);
  }
  loadCaptcha();
}

document.getElementById('loginForm').addEventListener('submit', async (e) => {
  e.preventDefault();
  const f = new FormData(e.target);
  const errBox = document.getElementById('loginErr');
  errBox.hidden = true;
  try {
    const r = await api('POST', '/auth/login', {
      nickname: f.get('nickname'),
      password: f.get('password'),
      captcha_id: captchaId,
      captcha_answer: f.get('captcha_answer'),
    });
    token = r.token;
    const me = await api('GET', '/me');
    if (!STAFF.includes(me.role)) {
      token = null;
      throw new Error('الحساب ده مش أدمن ولا مشرف');
    }
    sessionStorage.setItem('wanas_admin_token', token);
    Sound.unlock();   // الضغطة على "دخول" بتسمح للمتصفح يشغل صوت
    start(me);
  } catch (err) {
    errBox.textContent = err.message;
    errBox.hidden = false;
    loadCaptcha();
  }
});

function logout() {
  if (token) fetch(API + '/auth/logout', { method: 'POST', headers: { Authorization: 'Bearer ' + token } }).catch(() => {});
  token = null;
  role = null;
  prevCounts = null;
  clearInterval(start._t);
  sessionStorage.removeItem('wanas_admin_token');
  showLogin();
}
document.getElementById('logout').addEventListener('click', logout);

// ---------- tabs ----------
let tab = 'stats';
document.getElementById('tabs').addEventListener('click', (e) => {
  const b = e.target.closest('button[data-tab]');
  if (!b) return;
  tab = b.dataset.tab;
  document.querySelectorAll('#tabs button').forEach((x) => x.classList.toggle('on', x === b));
  render();
});

const views = {
  async stats() {
    const s = await api('GET', '/admin/stats');
    const items = [
      ['المستخدمين', s.users], ['أونلاين دلوقتي', s.online], ['جداد الأسبوع ده', s.new_week],
      ['🆘 إيذاء نفس (مفتوح)', s.open_self_harm], ['تنبيهات مفتوحة', s.open_flags], ['بلاغات مفتوحة', s.open_reports],
      ['💳 مدفوعات مستنية', s.payments_to_check], ['📝 مستني مراجعة', s.pending_review], ['أطفال مستنيين موافقة', s.kids_pending], ['محظورين', s.banned],
    ];
    return el('div', { class: 'stats' }, items.map(([l, v]) => el('div', { class: 'card stat' }, el('b', {}, v ?? 0), el('span', {}, l))));
  },

  async flags() {
    const rows = await api('GET', '/admin/flags');
    return el('div', { class: 'card' },
      el('p', { class: 'muted' }, 'رسايل فيها كلام عن إيذاء النفس (اتبعتت وظهرلها 🆘) أو تنبيه تنمر (اترفضت). ممكن تكلم الشخص من حساب مشرف أو دكتور.'),
      table(['النوع', 'المستخدم', 'الرسالة', 'المكان', 'الوقت', ''], rows.map((f) => el('tr', {},
        el('td', {}, el('span', { class: 'tag ' + (f.kind === 'self_harm' ? 'danger' : '') }, f.kind === 'self_harm' ? '🆘 إيذاء نفس' : 'تنمر'),
          ' ', el('span', { class: 'muted' }, f.source === 'ai' ? 'AI' : 'كلمات')),
        el('td', {}, `${f.avatar} ${f.nickname}`, el('br'), el('span', { class: 'muted' }, groupName[f.age_group])),
        el('td', {}, el('div', { class: 'msg' }, f.body)),
        el('td', {}, f.place),
        el('td', {}, fmt(f.created_at)),
        el('td', {},
          action('اتعامل معاه', 'b-p', () => api('POST', `/admin/flags/${f.id}/handle`)),
          action('حظر', 'b-r', () => api('POST', `/admin/users/${f.user_id}/ban`), `تحظر ${f.nickname}؟`)),
      ))));
  },

  async reports() {
    const rows = await api('GET', '/admin/reports');
    return el('div', { class: 'card' }, table(['المبلَّغ عنه', 'السبب', 'السياق', 'المبلِّغ', 'الوقت', ''], rows.map((r) => el('tr', {},
      el('td', {}, `${r.reported_avatar} ${r.reported_nickname}`, el('br'),
        el('span', { class: 'muted' }, `${groupName[r.reported_age_group]} • ${r.total_reports} بلاغ`),
        r.reported_banned ? el('span', { class: 'tag danger' }, ' محظور') : null),
      el('td', {}, r.reason),
      el('td', {}, el('div', { class: 'msg' }, r.context || '—')),
      el('td', {}, r.reporter_nickname),
      el('td', {}, fmt(r.created_at)),
      el('td', {},
        action('تجاهل', 'b-g', () => api('POST', `/admin/reports/${r.id}`, { action: 'dismiss' })),
        action('كتم 24 ساعة', 'b-g', () => api('POST', `/admin/reports/${r.id}`, { action: 'mute' })),
        action('حظر', 'b-r', () => api('POST', `/admin/reports/${r.id}`, { action: 'ban' }), `تحظر ${r.reported_nickname}؟`)),
    ))));
  },

  async users() {
    const q = views.users.q || '';
    const rows = await api('GET', '/admin/users?q=' + encodeURIComponent(q));
    const search = el('form', { onsubmit: (e) => { e.preventDefault(); views.users.q = e.target.q.value; render(); } },
      el('input', { name: 'q', value: q, placeholder: 'دوّر بالاسم المستعار' }), ' ', el('button', { class: 'act b-p' }, 'بحث'));
    return el('div', { class: 'card' }, search, el('br'), table(['المستخدم', 'الفئة', 'الدور', 'الحالة', 'آخر ظهور', ''], rows.map((u) => {
      const roleSel = el('select', {}, ['user', 'moderator', 'admin'].map((r) => el('option', { value: r, selected: u.role === r }, roleName[r])));
      return el('tr', {},
        el('td', {}, `${u.avatar} ${u.nickname}`, el('br'), el('span', { class: 'muted' }, `💜 ${u.thanks_count} • 🚩 ${u.reports_count}`)),
        el('td', {}, groupName[u.age_group], u.age_group === 'kids' && !u.parent_consent ? el('span', { class: 'tag danger' }, ' مستني ولي الأمر') : null),
        el('td', {}, u.role === 'doctor' ? roleName.doctor : roleSel,
          u.role !== 'doctor' ? action('حفظ', 'b-g', () => api('POST', `/admin/users/${u.id}/role`, { role: roleSel.value })) : null),
        el('td', {}, u.is_banned ? el('span', { class: 'tag danger' }, 'محظور')
          : u.muted_until && new Date(u.muted_until) > new Date() ? el('span', { class: 'tag' }, 'مكتوم') : el('span', { class: 'tag ok' }, 'تمام')),
        el('td', {}, fmt(u.last_seen)),
        el('td', {}, u.is_banned || u.muted_until
          ? action('فك الحظر', 'b-g', () => api('POST', `/admin/users/${u.id}/unban`))
          : action('حظر', 'b-r', () => api('POST', `/admin/users/${u.id}/ban`), `تحظر ${u.nickname}؟`)));
    })));
  },

  async doctors() {
    const rows = await api('GET', '/admin/doctors');
    const form = el('form', {
      class: 'grid',
      onsubmit: async (e) => {
        e.preventDefault();
        const f = Object.fromEntries(new FormData(e.target));
        try { await api('POST', '/admin/doctors', f); toast('اتضاف ✅'); render(); } catch (err) { toast(err.message); }
      },
    },
    el('label', {}, 'الاسم المستعار في التطبيق', el('br'), el('input', { name: 'nickname', required: true })),
    el('label', {}, 'الاسم الحقيقي', el('br'), el('input', { name: 'full_name', required: true, placeholder: 'د. ...' })),
    el('label', {}, 'التخصص', el('br'), el('input', { name: 'specialty', required: true, placeholder: 'أخصائي نفسي' })),
    el('label', {}, 'سعر الجلسة (جنيه، 0 = مجاني)', el('br'), el('input', { name: 'session_price', type: 'number', min: 0, value: 0 })),
    el('label', {}, 'مدة الجلسة (دقيقة)', el('br'), el('input', { name: 'session_minutes', type: 'number', min: 15, max: 120, value: 45 })),
    el('label', { style: 'grid-column:1/-1' }, 'نبذة', el('br'), el('textarea', { name: 'bio', rows: 2, style: 'width:100%' })),
    el('button', { class: 'act b-p' }, '+ أضف دكتور'));

    return el('div', {},
      el('div', { class: 'card' }, el('h3', {}, 'إضافة دكتور'),
        el('p', { class: 'muted' }, 'الدكتور يعمل حساب كبار من التطبيق الأول، وبعدين اكتب اسمه المستعار هنا. اتأكد من شهادته وترخيصه قبل ما تضيفه.'), form),
      el('div', { class: 'card' }, table(['الدكتور', 'التخصص', 'السعر', 'متاح', 'جلسات', ''], rows.map((d) => {
        const price = el('input', { type: 'number', min: 0, value: d.session_price, style: 'width:90px' });
        return el('tr', {},
          el('td', {}, d.full_name, el('br'), el('span', { class: 'muted' }, '@' + d.nickname)),
          el('td', {}, d.specialty),
          el('td', {}, price, ' ', action('حفظ', 'b-g', () => api('PUT', `/admin/doctors/${d.user_id}`, { session_price: +price.value }))),
          el('td', {}, d.available ? '✅' : '—'),
          el('td', {}, d.sessions),
          el('td', {}, action('شيله', 'b-r', () => api('DELETE', `/admin/doctors/${d.user_id}`), `تشيل ${d.full_name} من الدكاترة؟`)));
      }))));
  },

  async bookings() {
    const rows = await api('GET', '/admin/bookings');
    const st = { awaiting_payment: 'مستني الدفع', confirmed: 'متأكد', cancelled: 'ملغي', done: 'خلص' };
    return el('div', { class: 'card' },
      el('p', { class: 'muted' }, 'الحجوزات المدفوعة بتستنى لحد ما تتأكد إن التحويل وصل (رقم العملية اللي كتبه المستخدم) وتدوس "أكد الدفع".'),
      table(['الميعاد', 'الدكتور', 'المستخدم', 'السعر', 'رقم العملية', 'الحالة', ''], rows.map((b) => el('tr', {},
        el('td', {}, fmt(b.starts_at)),
        el('td', {}, b.doctor_name),
        el('td', {}, b.patient_nickname),
        el('td', {}, b.price ? b.price + ' ج' : 'مجاني'),
        el('td', {}, b.payment_ref || '—'),
        el('td', {}, el('span', { class: 'tag ' + (b.status === 'confirmed' ? 'ok' : b.status === 'cancelled' ? 'danger' : '') }, st[b.status])),
        el('td', {},
          b.status === 'awaiting_payment' ? action('أكد الدفع', 'b-p', () => api('POST', `/admin/bookings/${b.id}/confirm`)) : null,
          b.status === 'confirmed' ? action('خلصت', 'b-g', () => api('POST', `/admin/bookings/${b.id}/done`)) : null,
          ['awaiting_payment', 'confirmed'].includes(b.status)
            ? action('الغي', 'b-r', () => api('POST', `/admin/bookings/${b.id}/cancel`), 'تلغي الحجز؟') : null),
      ))));
  },

  // ---------- المراجعة (قصص، صور التحدي، الونيس الموثوق، ونس+) ----------
  async review() {
    const q = await api('GET', '/staff/queue');
    const act = (kind, id) => [
      action('موافقة', 'b-p', () => api('POST', `/staff/${kind}/${id}`, { action: 'approve' })),
      action('رفض', 'b-r', () => api('POST', `/staff/${kind}/${id}`, { action: 'reject' })),
    ];
    const photo = (id) => {
      const img = el('img', { alt: 'صورة التحدي', style: 'max-width:260px;max-height:220px;border-radius:12px;display:block' });
      fetch(`${API}/weekly/entries/${id}/photo`, { headers: { Authorization: 'Bearer ' + token } })
        .then((r) => (r.ok ? r.blob() : Promise.reject()))
        .then((b) => (img.src = URL.createObjectURL(b)))
        .catch(() => img.replaceWith(el('span', { class: 'muted' }, 'الصورة مش متاحة')));
      return img;
    };
    const sections = [
      ['🌱 قصص نجاة', q.stories || [], ['العنوان والقصة', 'الفئة', 'الوقت', ''], (s) => el('tr', {},
        el('td', {}, el('b', {}, s.title), el('div', { class: 'msg' }, s.body)),
        el('td', {}, groupName[s.age_group]), el('td', {}, fmt(s.created_at)), el('td', {}, act('stories', s.id)))],
      ['📸 صور التحدي (ارفض أي صورة فيها وش أو عنوان)', q.photos || [], ['الصورة', 'الكلام', 'الوقت', ''], (p) => el('tr', {},
        el('td', {}, photo(p.id)), el('td', {}, el('div', { class: 'msg' }, p.body || '—')),
        el('td', {}, fmt(p.created_at)), el('td', {}, act('photos', p.id)))],
      ['🎧 طلبات الونيس الموثوق', q.trusted || [], ['المستخدم', 'الاختبار', 'شكر / بلاغات', 'من', ''], (t) => el('tr', {},
        el('td', {}, t.nickname, el('br'), el('span', { class: 'muted' }, groupName[t.age_group])),
        el('td', {}, `${t.quiz_score}/5`), el('td', {}, `💜 ${t.thanks} • 🚩 ${t.reports}`),
        el('td', {}, fmt(t.joined_at)), el('td', {}, act('trusted', t.user_id)))],
    ];
    if (isAdmin()) sections.push(['✨ ونس+ والتبرعات (اتأكد من التحويل الأول)', q.plus || [], ['المستخدم', 'النوع', 'المبلغ', 'رقم العملية', ''], (p) => el('tr', {},
      el('td', {}, p.nickname), el('td', {}, p.kind === 'plus' ? 'اشتراك' : 'تبرع'), el('td', {}, p.amount + ' ج'),
      el('td', {}, p.payment_ref), el('td', {}, act('plus', p.id)))]);
    return el('div', {}, sections.map(([title, rows, heads, row]) =>
      el('div', { class: 'card' }, el('h3', {}, `${title} (${rows.length})`), table(heads, rows.map(row)))));
  },

  // ---------- التحليلات (أرقام مجمعة من غير هوية) ----------
  async analytics() {
    const days = views.analytics.days || 30;
    const a = await api('GET', '/staff/analytics?days=' + days);
    const k = a.k;
    const show = (v) => (v === null || v === undefined ? `<${k}` : v);
    const bars = (rows) => {
      const mx = Math.max(1, ...rows.map((r) => +r.n || 0));
      return table(['', 'العدد', ''], rows.map((r) => el('tr', {},
        el('td', {}, r.label), el('td', {}, show(r.n)),
        el('td', { style: 'width:50%' }, el('div', { class: 'bar', style: `width:${((+r.n || 0) / mx) * 100}%` })))));
    };
    const hours = (arr, cls = '') => {
      const mx = Math.max(1, ...arr.map((v) => +v || 0));
      return el('div', {},
        el('div', { class: 'hours ' + cls }, arr.map((v, h) => el('div', { title: `${h}:00 — ${show(v)}`, style: `height:${((+v || 0) / mx) * 100}%` }))),
        el('div', { class: 'hlabels' }, arr.map((_, h) => el('span', {}, h % 3 === 0 ? h : ''))));
    };
    const usageLabels = {
      new_users: 'مستخدمين جداد', active_mood_users: 'سجلوا مزاجهم', metoo_posts: 'جمل "أنا كمان"', metoo_reactions: 'ضغطات "أنا كمان"',
      kind_letters: 'رسايل لحد غريب', kind_letters_felt: 'رسايل فرقت مع حد', future_letters: 'رسايل للمستقبل', stories: 'قصص منشورة',
      weekly_entries: 'مشاركات التحدي', listener_chats: 'محادثات ونيس موثوق', duty_chats: 'محادثات المناوبة', trusted_listeners: 'ونيس موثوق',
    };
    const moodLabels = ['😢 وحش', '😔 مش تمام', '😐 عادي', '🙂 كويس', '😄 حلو'];
    const picker = el('div', {}, [7, 30, 90, 365].map((d) => el('button', {
      class: 'act ' + (d === days ? 'b-p' : 'b-g'),
      onclick: () => { views.analytics.days = d; render(); },
    }, d === 365 ? 'سنة' : `${d} يوم`)));
    return el('div', {},
      el('div', { class: 'card' }, picker,
        el('p', { class: 'muted' }, `🔒 كل الأرقام مجمعة ومفيهاش هوية. أي رقم أقل من ${k} بيظهر "<${k}".`)),
      el('div', { class: 'stats' }, Object.entries(a.usage).map(([key, v]) =>
        el('div', { class: 'card stat' }, el('b', {}, show(v)), el('span', {}, usageLabels[key] || key)))),
      el('div', { class: 'card' }, el('h3', {}, 'أكتر أسباب الوحدة'), bars(a.reasons)),
      el('div', { class: 'card' }, el('h3', {}, 'الساعات اللي الناس بتبقى فيها وحيدة'), el('p', { class: 'muted' }, 'تسجيلات مزاج وحش (1-2) حسب الساعة'), hours(a.lonely_hours, 'peach')),
      el('div', { class: 'card' }, el('h3', {}, 'النشاط حسب الساعة'), el('p', { class: 'muted' }, 'رسايل خاصة + دواير'), hours(a.hours)),
      el('div', { class: 'card' }, el('h3', {}, 'توزيع المزاج'), bars(a.moods.map((n, i) => ({ label: moodLabels[i], n })))),
      el('div', { class: 'card' }, el('h3', {}, 'الفئات العمرية'), bars(a.age_groups.map((r) => ({ ...r, label: groupName[r.label] || r.label })))),
      el('div', { class: 'card' }, el('h3', {}, 'اللهجات'), bars(a.dialects)),
      a.assessments.length ? el('div', { class: 'card' }, el('h3', {}, 'نتايج الاختبارات'), bars(a.assessments)) : null,
    );
  },

  // ---------- قاعدة البيانات (عرض بس) ----------
  async db() {
    const st = views.db.state || (views.db.state = { table: null, page: 1, q: '' });
    const tables = await api('GET', '/admin/db');
    if (!st.table && tables.length) st.table = (tables.find((t) => t.name === 'users') || tables[0]).name;

    const list = el('div', { class: 'card dblist' },
      el('h3', {}, `الجداول (${tables.length})`),
      tables.map((t) => el('button', {
        class: t.name === st.table ? 'on' : '',
        onclick: () => { Object.assign(st, { table: t.name, page: 1, q: '' }); render(); },
      }, el('span', {}, t.name), el('span', { class: 'muted' }, Number(t.rows).toLocaleString('ar-EG')))));

    if (!st.table) return el('div', { class: 'dbwrap' }, list, el('div', { class: 'card' }, 'مفيش جداول'));

    const d = await api('GET', `/admin/db/${st.table}?page=${st.page}&q=${encodeURIComponent(st.q)}`);
    const cell = (c, v) => {
      if (d.hidden.includes(c.column_name)) return el('td', { class: 'lock', title: 'مخفي للخصوصية / الأمان' }, '🔒');
      if (v === null) return el('td', { class: 'muted' }, 'null');
      if (typeof v === 'boolean') return el('td', {}, v ? '✅' : '—');
      const text = String(v);
      return el('td', { title: text }, c.data_type.startsWith('timestamp') ? fmt(text) : text);
    };
    const search = el('form', { onsubmit: (e) => { e.preventDefault(); st.q = e.target.q.value; st.page = 1; render(); } },
      el('input', { name: 'q', value: st.q, placeholder: 'دوّر في الجدول ده' }), ' ', el('button', { class: 'act b-p' }, 'بحث'),
      st.q ? el('button', { type: 'button', class: 'act b-g', onclick: () => { st.q = ''; st.page = 1; render(); } }, 'امسح البحث') : null);
    const pager = el('div', {},
      el('button', { class: 'act b-g', disabled: d.page <= 1, onclick: () => { st.page--; render(); } }, '→ السابق'),
      ` صفحة ${d.page} من ${d.pages} • ${d.total.toLocaleString('ar-EG')} صف `,
      el('button', { class: 'act b-g', disabled: d.page >= d.pages, onclick: () => { st.page++; render(); } }, 'التالي ←'),
      ' ', el('button', { class: 'act b-g', onclick: () => exportCsv(d) }, '⬇️ CSV للصفحة دي'));

    return el('div', { class: 'dbwrap' }, list,
      el('div', { class: 'card' },
        el('h3', {}, `📋 ${d.table}`),
        el('p', { class: 'muted' }, 'عرض بس — مفيش تعديل من هنا. الباسوردات والتوكنات والرسايل الخاصة 🔒 مبتظهرش.'),
        search, el('br'), pager, el('br'),
        el('div', { class: 'scroll' }, d.rows.length
          ? el('table', {},
            el('thead', {}, el('tr', {}, d.columns.map((c) => el('th', { title: c.data_type }, c.column_name)))),
            el('tbody', {}, d.rows.map((r) => el('tr', {}, d.columns.map((c) => cell(c, r[c.column_name]))))))
          : el('p', { class: 'muted' }, 'الجدول فاضي'))));
  },
};

function exportCsv(d) {
  const esc = (v) => {
    const t = v === null || v === undefined ? '' : String(v);
    // نمنع formula injection في Excel
    const safe = /^[=+\-@\t\r]/.test(t) ? "'" + t : t;
    return '"' + safe.replace(/"/g, '""') + '"';
  };
  const cols = d.columns.map((c) => c.column_name);
  const lines = [cols.map(esc).join(','), ...d.rows.map((r) => cols.map((c) => (d.hidden.includes(c) ? '' : esc(r[c]))).join(','))];
  const blob = new Blob(['﻿' + lines.join('\r\n')], { type: 'text/csv;charset=utf-8' });
  const a = el('a', { href: URL.createObjectURL(blob), download: `${d.table}-page${d.page}.csv` });
  document.body.append(a);
  a.click();
  a.remove();
}

async function render() {
  const view = document.getElementById('view');
  view.replaceChildren(el('p', { class: 'muted' }, 'بيحمّل…'));
  try {
    view.replaceChildren(await views[tab]());
  } catch (err) {
    view.replaceChildren(el('div', { class: 'card' }, el('p', { class: 'tag danger' }, err.message)));
  }
  refreshBadges();
}

// بنقارن الأرقام بالمرة اللي فاتت — لو زادت يبقى في حاجة جديدة → صوت + إشعار
let prevCounts = null;

async function refreshBadges() {
  try {
    let c;
    if (isAdmin()) {
      const s = await api('GET', '/admin/stats');
      c = { self_harm: +s.open_self_harm || 0, flags: +s.open_flags || 0, reports: +s.open_reports || 0,
            review: +s.pending_review || 0, pay: +s.payments_to_check || 0 };
    } else {
      const qd = await api('GET', '/staff/queue');
      c = { self_harm: 0, flags: 0, reports: 0, pay: 0,
            review: ['stories', 'photos', 'trusted', 'plus'].reduce((n, k) => n + (qd[k] || []).length, 0) };
    }
    document.getElementById('nFlags').textContent = c.flags || '';
    document.getElementById('nReports').textContent = c.reports || '';
    document.getElementById('nReview').textContent = c.review || '';
    document.getElementById('nPay').textContent = c.pay || '';

    if (prevCounts) {
      const up = (k) => c[k] > prevCounts[k];
      if (up('self_harm')) notify('🆘 تنبيه إيذاء نفس جديد', 'افتح تبويب تنبيهات الأمان دلوقتي', true);
      else if (up('flags')) notify('⚠️ تنبيه أمان جديد', 'تنبيهات الأمان');
      if (up('reports')) notify('🚩 بلاغ جديد', 'البلاغات');
      if (up('pay')) notify('💳 دفع مستني تأكيد', 'الحجوزات');
      if (up('review')) notify('📝 حاجة جديدة مستنية مراجعة', 'المراجعة');
    }
    prevCounts = c;
  } catch (_) {}
}

function start(me) {
  role = me.role;
  document.getElementById('login').hidden = true;
  document.getElementById('app').hidden = false;
  // المشرف بيشوف المراجعة بس
  document.querySelectorAll('#tabs button[data-admin]').forEach((b) => (b.hidden = !isAdmin()));
  if (!isAdmin()) tab = 'review';
  document.querySelectorAll('#tabs button').forEach((x) => x.classList.toggle('on', x.dataset.tab === tab));
  Sound.paint();
  render();
  clearInterval(start._t);
  start._t = setInterval(refreshBadges, 20000);   // كل 20 ثانية
}

if (token) {
  api('GET', '/me').then((me) => (STAFF.includes(me.role) ? start(me) : logout())).catch(logout);
} else {
  showLogin();
}
