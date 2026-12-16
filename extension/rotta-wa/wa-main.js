// WhatsApp Web, page side: creates the driver's group with WA-JS.
// Requests from the Rotta chat run right away. A request opened from a
// pasted link (web.whatsapp.com/#rotta=...) asks for confirmation first,
// because any page could build such a link.
(() => {
  const FROM_RELAY = 'rotta-wa-relay';
  const TO_RELAY = 'rotta-wa-main';
  const LINK_KEY = '#rotta=';
  const MAX_PARTICIPANTS = 10;
  const NAME_LIMIT = 100;
  const WELCOME_LIMIT = 4000;

  const STARTED_KEY = 'rottaWaStarted';

  // WhatsApp Web may rewrite the address while it loads: keep the link now.
  let pendingHash = location.hash;
  const seen = new Set();
  const queue = [];
  let ready = false;
  let draining = false;

  // Jobs that already reached WhatsApp survive a page reload here, so a
  // request handed out again after a reload never creates a second group.
  const startedIds = () => {
    try {
      const list = JSON.parse(sessionStorage.getItem(STARTED_KEY) || '[]');
      return Array.isArray(list) ? list : [];
    } catch (error) {
      return [];
    }
  };
  const markStarted = id => {
    try {
      sessionStorage.setItem(STARTED_KEY, JSON.stringify([...startedIds().filter(item => item !== id), id].slice(-50)));
    } catch (error) {
      // Storage off: the in-memory list still covers this page.
    }
  };

  const post = (type, payload) => window.postMessage({ source: TO_RELAY, type, payload }, location.origin);
  const status = (id, value, extra = {}) => {
    if (!String(id).startsWith('link-')) post('status', { id, status: value, ...extra });
  };

  // Brazilian numbers: 55 + DDD + 8 or 9 digits. "0 21 11 9..." (trunk zero
  // plus carrier code) loses the zero and the carrier first.
  const normalizePhone = value => {
    let digits = String(value || '').replace(/\D/g, '').replace(/^0+/, '');
    if ((digits.length === 12 || digits.length === 13) && !digits.startsWith('55')) digits = digits.slice(2);
    if (digits.length === 10 || digits.length === 11) digits = `55${digits}`;
    return /^55[1-9][1-9]\d{8,9}$/.test(digits) ? digits : '';
  };
  // The same person with or without the ninth digit.
  const personKey = digits => `${digits.slice(2, 4)}${digits.slice(-8)}`;

  const cleanJob = raw => {
    const job = raw && typeof raw === 'object' ? raw : {};
    const name = String(job.name || '').replace(/\s+/g, ' ').trim().slice(0, NAME_LIMIT);
    const welcome = String(job.welcome || '').trim().slice(0, WELCOME_LIMIT);
    const list = Array.isArray(job.participants) ? job.participants : [];
    if (list.length > MAX_PARTICIPANTS) throw new Error(`No máximo ${MAX_PARTICIPANTS} participantes por grupo.`);
    const keys = new Set();
    const people = [];
    list.forEach(person => {
      const entry = { label: String(person?.label || '').slice(0, 60), phone: normalizePhone(person?.phone) };
      // The same person twice (with and without the ninth digit) goes in once.
      if (entry.phone) {
        const key = personKey(entry.phone);
        if (keys.has(key)) return;
        keys.add(key);
      }
      people.push(entry);
    });
    return { name, welcome, people };
  };

  const errorText = error => {
    const message = String(error?.message || error || '');
    return message || 'Erro desconhecido no WhatsApp Web.';
  };

  const run = async ({ id, job: raw }) => {
    const job = cleanJob(raw);
    if (!job.name) throw new Error('O grupo está sem nome.');
    const invalid = job.people.filter(person => !person.phone).map(person => person.label || 'número');
    if (invalid.length) throw new Error(`Número inválido: ${invalid.join(', ')}.`);

    const WPP = window.WPP;
    const me = String(WPP.conn.getMyUserId()?.user || '');
    const myKey = me ? personKey(me) : '';
    const others = job.people.filter(person => personKey(person.phone) !== myKey);
    if (!others.length) throw new Error('Não há ninguém além de você para pôr no grupo.');

    status(id, 'checking');
    const found = [];
    const missing = [];
    for (const person of others) {
      // eslint-disable-next-line no-await-in-loop
      const exists = await WPP.contact.queryExists(`${person.phone}@c.us`);
      if (exists?.wid) {
        found.push({ ...person, wid: exists.wid.toString(), lid: exists.lid ? exists.lid.toString() : '' });
      } else missing.push(person.label || person.phone);
    }
    if (!found.length) throw new Error(`Nenhum número tem WhatsApp: ${missing.join(', ')}.`);

    status(id, 'creating');
    markStarted(id);
    const created = await WPP.group.create(job.name, found.map(person => person.wid));
    const groupId = created.gid.toString();
    const results = created.participants || {};
    const added = [];
    const blocked = [];
    const unknown = [];
    const nameOf = person => person.label || person.phone;
    found.forEach(person => {
      // WhatsApp may answer by phone (@c.us) or by LID (@lid).
      const result = results[person.wid] || (person.lid && results[person.lid]) || null;
      if (!result) unknown.push(person);
      else if (Number(result.code) === 200) added.push(nameOf(person));
      else blocked.push(person);
    });
    if (unknown.length) {
      let members = null;
      try {
        members = new Set((await WPP.group.getParticipants(groupId)).map(member => member.id.toString()));
      } catch (error) {
        members = null;
      }
      unknown.forEach(person => {
        // Without the member list, the group was created with them: count as added.
        if (!members || members.has(person.wid) || (person.lid && members.has(person.lid))) added.push(nameOf(person));
        else blocked.push(person);
      });
    }
    const invited = blocked.map(nameOf);

    let link = '';
    try {
      link = `https://chat.whatsapp.com/${await WPP.group.getInviteCode(groupId)}`;
    } catch (error) {
      link = '';
    }

    let welcomeSent = false;
    if (job.welcome) {
      status(id, 'welcome');
      try {
        await WPP.chat.sendTextMessage(groupId, job.welcome);
        welcomeSent = true;
      } catch (error) {
        welcomeSent = false;
      }
    }
    // Someone whose privacy blocks being added gets the invite in private.
    if (link && blocked.length) {
      for (const person of blocked) {
        // eslint-disable-next-line no-await-in-loop
        await WPP.chat.sendTextMessage(person.wid, `Entre no grupo ${job.name}: ${link}`).catch(() => {});
      }
    }
    return { groupId, name: job.name, link, added, invited, missing, welcomeSent };
  };

  const execute = async task => {
    try {
      const result = await run(task);
      status(task.id, 'done', result);
      return result;
    } catch (error) {
      status(task.id, 'error', { error: errorText(error) });
      throw error;
    }
  };

  // ---- Link requests: a small confirmation card on top of WhatsApp Web ----
  const card = () => {
    let host = document.getElementById('rotta-wa-card');
    if (host) return host;
    host = document.createElement('div');
    host.id = 'rotta-wa-card';
    host.setAttribute('role', 'dialog');
    host.setAttribute('aria-label', 'Rotta Controller WhatsApp');
    host.style.cssText = [
      'position:fixed', 'top:24px', 'right:24px', 'z-index:2147483647', 'width:360px', 'max-width:calc(100vw - 48px)',
      'background:#fbf8f2', 'color:#2b2620', 'border:1px solid #e3dccf', 'border-radius:16px',
      'box-shadow:0 18px 50px rgba(30,20,10,.25)', 'padding:18px', 'font:14px/1.45 system-ui,-apple-system,"Segoe UI",sans-serif',
    ].join(';');
    document.body.appendChild(host);
    return host;
  };
  const el = (tag, text, style) => {
    const node = document.createElement(tag);
    if (text != null) node.textContent = text;
    if (style) node.style.cssText = style;
    return node;
  };
  const button = (text, primary) => el('button', text, [
    'border:0', 'border-radius:999px', 'padding:8px 16px', 'font:600 14px system-ui,sans-serif', 'cursor:pointer',
    primary ? 'background:#b06240;color:#fff' : 'background:#ece5d8;color:#2b2620',
  ].join(';'));

  const showMessage = message => {
    const host = card();
    host.replaceChildren(el('div', message));
    const close = button('Fechar', false);
    close.style.marginTop = '10px';
    close.onclick = () => host.remove();
    host.append(close);
  };

  const showConfirm = task => {
    let job;
    try {
      job = cleanJob(task.job);
    } catch (error) {
      showMessage(errorText(error));
      return;
    }
    const host = card();
    host.replaceChildren();
    host.append(el('div', 'Rotta Controller WhatsApp', 'font-size:12px;color:#7a6f60;margin-bottom:4px'));
    host.append(el('div', 'Criar este grupo?', 'font-size:17px;font-weight:700;margin-bottom:10px'));
    host.append(el('div', job.name, 'font-weight:600;margin-bottom:8px;word-break:break-word'));
    const list = el('ul', null, 'margin:0 0 10px;padding-left:18px;color:#4a4238');
    job.people.forEach(person => list.append(el('li', `${person.label || 'Participante'}: ${person.phone ? `+${person.phone}` : 'número inválido'}`)));
    host.append(list);
    if (job.welcome) {
      host.append(el('div', 'Mensagem de boas-vindas', 'font-size:12px;color:#7a6f60'));
      host.append(el('div', job.welcome, 'white-space:pre-wrap;max-height:120px;overflow:auto;background:#f1ebe0;border-radius:10px;padding:8px 10px;margin:4px 0 12px'));
    }
    const actions = el('div', null, 'display:flex;gap:8px;justify-content:flex-end');
    const cancel = button('Cancelar', false);
    const create = button('Criar grupo', true);
    cancel.onclick = () => host.remove();
    create.onclick = async () => {
      create.disabled = true;
      cancel.disabled = true;
      create.textContent = 'Criando…';
      try {
        const result = await execute(task);
        host.replaceChildren();
        host.append(el('div', 'Grupo criado', 'font-size:17px;font-weight:700;color:#2f6b4f;margin-bottom:6px'));
        host.append(el('div', result.name, 'font-weight:600;margin-bottom:8px;word-break:break-word'));
        if (result.invited.length) host.append(el('div', `Convite enviado no privado para: ${result.invited.join(', ')}.`, 'margin-bottom:6px'));
        if (result.missing.length) host.append(el('div', `Sem WhatsApp: ${result.missing.join(', ')}.`, 'margin-bottom:6px;color:#a3402e'));
        if (result.link) {
          const copy = button('Copiar link do grupo', true);
          copy.onclick = () => navigator.clipboard.writeText(result.link).then(() => { copy.textContent = 'Link copiado'; });
          host.append(copy);
        }
        const close = button('Fechar', false);
        close.style.marginLeft = '8px';
        close.onclick = () => host.remove();
        host.append(close);
      } catch (error) {
        create.disabled = false;
        cancel.disabled = false;
        create.textContent = 'Tentar de novo';
        host.querySelector('[data-error]')?.remove();
        const message = el('div', errorText(error), 'color:#a3402e;margin:0 0 10px');
        message.dataset.error = '1';
        host.insertBefore(message, actions);
      }
    };
    actions.append(cancel, create);
    host.append(actions);
  };

  const readLink = hash => {
    if (!hash || !hash.startsWith(LINK_KEY)) return;
    const encoded = hash.slice(LINK_KEY.length);
    if (location.hash.startsWith(LINK_KEY)) history.replaceState(null, '', location.pathname + location.search);
    try {
      const json = decodeURIComponent(escape(atob(encoded.replace(/-/g, '+').replace(/_/g, '/'))));
      enqueue(`link-${Date.now()}`, JSON.parse(json), true);
    } catch (error) {
      showMessage('Este link do grupo está incompleto. Copie o link de novo no chat da Rotta.');
    }
  };

  // ---- Queue ----
  // One job at a time: two groups are never created in parallel.
  const drain = async () => {
    if (!ready || draining) return;
    draining = true;
    try {
      while (queue.length) {
        const task = queue.shift();
        if (task.fromLink) showConfirm(task);
        // eslint-disable-next-line no-await-in-loop
        else await execute(task).catch(() => {});
      }
    } finally {
      draining = false;
    }
  };

  const loggedOut = () => {
    const WPP = window.WPP;
    try {
      return Boolean(WPP?.isReady && !WPP.conn.isAuthenticated());
    } catch (error) {
      return false;
    }
  };

  function enqueue(id, job, fromLink) {
    if (!id || seen.has(id)) return;
    seen.add(id);
    if (!fromLink && startedIds().includes(id)) return;
    const task = { id, job, fromLink, loginNotified: false };
    queue.push(task);
    if (!fromLink) {
      if (ready) status(id, 'checking');
      else if (loggedOut()) {
        task.loginNotified = true;
        status(id, 'login_required');
      } else status(id, 'waiting_whatsapp');
    }
    drain();
  }

  // Links opened while WhatsApp Web is already open (only the hash changes).
  window.addEventListener('hashchange', () => {
    if (!location.hash.startsWith(LINK_KEY)) return;
    if (ready) readLink(location.hash);
    else pendingHash = location.hash;
  });

  window.addEventListener('message', event => {
    if (event.source !== window || event.origin !== location.origin) return;
    const data = event.data;
    if (!data || data.source !== FROM_RELAY) return;
    if (data.type === 'hello' && ready) post('ready');
    if (data.type === 'run') enqueue(String(data.id || ''), data.job, false);
  });

  const watch = setInterval(() => {
    const WPP = window.WPP;
    if (!WPP?.isReady) return;
    if (!WPP.conn.isAuthenticated()) {
      queue.filter(task => !task.fromLink && !task.loginNotified).forEach(task => {
        task.loginNotified = true;
        status(task.id, 'login_required');
      });
      return;
    }
    if (!WPP.isFullReady) return;
    clearInterval(watch);
    ready = true;
    post('ready');
    const hash = pendingHash;
    pendingHash = '';
    readLink(hash);
    drain();
  }, 800);
})();
