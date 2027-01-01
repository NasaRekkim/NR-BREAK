const invoke = window.__TAURI_INTERNALS__?.invoke || window.__TAURI__?.core?.invoke || window.__TAURI__?.invoke;

function setCheckMessage(text, colorVar) {
  const bar = document.getElementById('checkBar');
  bar.textContent = '';
  const span = document.createElement('span');
  if (colorVar) span.style.color = colorVar;
  span.textContent = text;
  bar.appendChild(span);
}

async function refreshStatus() {
  if (!invoke) return;
  try {
    const st = await invoke('get_status');
    document.getElementById('appVersion').textContent = `NR-BREAK v${st.version}`;
    if (st.engine && st.engine.id && st.engine.version) {
      const badge = document.getElementById('engineBadge');
      if (badge) badge.textContent = `${st.engine.id} ${st.engine.version}`;
    }

    const btn = document.getElementById('powerBtn');
    const lbl = document.getElementById('powerLabel');
    const txt = document.getElementById('statusText');
    const dot = document.getElementById('dpiDot');

    txt.classList.remove('on', 'err');
    const state = st.dpi_state || (st.dpi_running ? 'running' : 'stopped');
    if (state === 'running') {
      btn.classList.add('active');
      lbl.textContent = 'ОТКЛЮЧИТЬ';
      txt.textContent = 'Обход активен · служба работает';
      txt.classList.add('on');
      dot.className = 'dot on';
    } else if (state === 'starting') {
      btn.classList.remove('active');
      lbl.textContent = 'ЗАПУСК...';
      txt.textContent = 'Запуск службы win-dpi-bypass...';
      dot.className = 'dot boot';
    } else if (state === 'recovering') {
      btn.classList.remove('active');
      lbl.textContent = 'ОСТАНОВКА...';
      txt.textContent = 'Остановка / восстановление службы...';
      dot.className = 'dot boot';
    } else if (state === 'error') {
      btn.classList.remove('active');
      lbl.textContent = 'ПОДКЛЮЧИТЬ';
      txt.textContent = 'Ошибка службы (проверьте логи)';
      txt.classList.add('err');
      dot.className = 'dot err';
    } else {
      btn.classList.remove('active');
      lbl.textContent = 'ПОДКЛЮЧИТЬ';
      txt.textContent = 'Обход отключён';
      dot.className = 'dot';
    }

    document.getElementById('autostartToggle').checked = st.autostart;

    const gw = document.getElementById('gwToggle');
    const gwDot = document.getElementById('gwDot');
    const gwSub = document.getElementById('gwSub');
    if (st.gateway_state === 'ready') {
      gw.checked = true;
      gwDot.className = 'dot on';
      gwSub.textContent = 'Готов · SOCKS5 127.0.0.1:9050';
    } else if (st.gateway_state === 'bootstrapping') {
      gw.checked = true;
      gwDot.className = 'dot boot';
      gwSub.textContent = 'Подключение к цепи Snowflake...';
    } else if (st.gateway_state === 'error') {
      gw.checked = false;
      gwDot.className = 'dot err';
      gwSub.textContent = 'Ошибка запуска Tor (см. логи)';
    } else {
      gw.checked = false;
      gwDot.className = 'dot';
      gwSub.textContent = 'Tor + Snowflake для Telegram / Geo-IP';
    }

    const spSub = document.getElementById('spotifySub');
    if (st.spotify_proxy) {
      spSub.textContent = `SOCKS5: ${st.spotify_proxy}`;
    } else {
      spSub.textContent = 'Пользовательский SOCKS5 · выключено';
    }
  } catch (e) {
    console.error(e);
  }
}

function showConfirm(title, message, okText = 'Продолжить', requestProxy = false) {
  return new Promise((resolve) => {
    const modal = document.getElementById('confirmModal');
    const titleEl = document.getElementById('confirmTitle');
    const msgEl = document.getElementById('confirmMessage');
    const okBtn = document.getElementById('confirmOkBtn');
    const cancelBtn = document.getElementById('confirmCancelBtn');
    const proxyInput = document.getElementById('confirmProxyInput');
    proxyInput.hidden = !requestProxy;
    proxyInput.value = '';
    proxyInput.setCustomValidity('');

    titleEl.textContent = title;
    msgEl.textContent = message;
    okBtn.textContent = okText;
    modal.classList.remove('hidden');
    if (requestProxy) proxyInput.focus();

    const cleanup = (result) => {
      modal.classList.add('hidden');
      okBtn.removeEventListener('click', onOk);
      cancelBtn.removeEventListener('click', onCancel);
      modal.removeEventListener('click', onBackdrop);
      document.removeEventListener('keydown', onKey);
      resolve(result);
    };
    const onOk = () => {
      if (!requestProxy) return cleanup(true);
      const address = proxyInput.value.trim();
      const match = address.match(/^[a-zA-Z0-9.-]+:([0-9]{1,5})$/);
      if (!match || Number(match[1]) < 1 || Number(match[1]) > 65535) {
        proxyInput.setCustomValidity('Введите адрес host:port, порт от 1 до 65535.');
        proxyInput.reportValidity();
        return;
      }
      proxyInput.setCustomValidity('');
      cleanup(address);
    };
    const onCancel = () => cleanup(false);
    const onBackdrop = (e) => { if (e.target === modal) cleanup(false); };
    const onKey = (e) => { if (e.key === 'Escape') cleanup(false); };

    okBtn.addEventListener('click', onOk);
    cancelBtn.addEventListener('click', onCancel);
    modal.addEventListener('click', onBackdrop);
    document.addEventListener('keydown', onKey);
  });
}

async function toggleBypass() {
  if (!invoke) return;
  const btn = document.getElementById('powerBtn');
  const txt = document.getElementById('statusText');
  const dot = document.getElementById('dpiDot');
  const autostart = document.getElementById('autostartToggle').checked;
  const wasActive = btn.classList.contains('active');
  btn.classList.add('busy');
  txt.classList.remove('on', 'err');
  txt.textContent = wasActive ? 'Остановка службы...' : 'Запуск службы...';
  dot.className = 'dot boot';
  try {
    await invoke('toggle_dpi', { stopConflicts: false, autostart });
    await refreshStatus();
  } catch (err) {
    const msg = String(err || '');
    if (msg.startsWith('CONFLICTS:')) {
      const list = msg.slice('CONFLICTS:'.length);
      const ok = await showConfirm(
        'Конфликтующие службы',
        `Обнаружены конфликтующие службы (${list}). Остановить их и включить NR-BREAK?`,
        'Остановить и включить'
      );
      if (ok) {
        try {
          await invoke('toggle_dpi', { stopConflicts: true, autostart });
          await refreshStatus();
          return;
        } catch (err2) {
          txt.textContent = String(err2);
          txt.classList.add('err');
        }
      }
    } else {
      txt.textContent = msg;
      txt.classList.add('err');
    }
  } finally {
    btn.classList.remove('busy');
  }
}

async function toggleAutostart() {
  if (!invoke) return;
  const checked = document.getElementById('autostartToggle').checked;
  await invoke('set_autostart', { enable: checked });
}

async function toggleGateway() {
  if (!invoke) return;
  const gw = document.getElementById('gwToggle');
  const checked = gw.checked;
  gw.disabled = true;
  if (checked) setCheckMessage('Запуск шлюза (при первом запуске скачивается Tor)...');
  try {
    await invoke('set_gateway', { enable: checked });
    await refreshStatus();
    if (checked) setCheckMessage('');
  } catch (e) {
    setCheckMessage(`Шлюз: ${e}`, 'var(--red)');
  } finally {
    gw.disabled = false;
  }
}

async function testGateway() {
  if (!invoke) return;
  const btn = document.getElementById('gwTestBtn');
  btn.disabled = true;
  setCheckMessage('Проверка шлюза 127.0.0.1:9050...');
  try {
    const ip = await invoke('test_gateway');
    setCheckMessage(`Шлюз работает · Внешний IP: ${ip}`, 'var(--green)');
  } catch (e) {
    setCheckMessage(String(e), 'var(--red)');
  } finally {
    btn.disabled = false;
  }
}

async function setupSpotify() {
  if (!invoke) return;
  const proxy = await showConfirm(
    'Настройка прокси Spotify',
    'Используйте только доверенный SOCKS5-прокси, которым вы управляете или которому доверяете. Владелец прокси может видеть сетевые метаданные. Закройте Spotify перед изменением настроек.',
    'Применить',
    true
  );
  if (!proxy) return;

  const btn = document.getElementById('spotifyBtn');
  btn.disabled = true;
  btn.textContent = '...';
  setCheckMessage('Применение настроек SOCKS5...');
  try {
    const px = await invoke('setup_spotify_proxy', { customProxy: proxy });
    setCheckMessage(`Spotify прокси: ${px} (перезапустите Spotify)`, 'var(--green)');
    await refreshStatus();
  } catch (e) {
    setCheckMessage(`Spotify: ${e}`, 'var(--red)');
  } finally {
    btn.disabled = false;
    btn.textContent = 'Настроить';
  }
}

async function disableSpotify() {
  if (!invoke) return;
  try {
    await invoke('disable_spotify_proxy');
    setCheckMessage('Прокси для Spotify отключён', 'var(--muted)');
    await refreshStatus();
  } catch (e) {
    setCheckMessage(`Spotify: ${e}`, 'var(--red)');
  }
}

async function runCheck() {
  if (!invoke) return;
  setCheckMessage('Проверка HTTP/TLS-доступности...');
  try {
    const res = await invoke('run_check');
    const bar = document.getElementById('checkBar');
    bar.textContent = '';
    for (const item of res) {
      const span = document.createElement('span');
      span.style.color = item.ok ? 'var(--green)' : 'var(--red)';
      span.textContent = `${item.name} ${item.ok ? `${item.ms}ms` : 'FAIL'}`;
      bar.appendChild(span);
    }
  } catch {
    setCheckMessage('Ошибка проверки', 'var(--red)');
  }
}

async function collectLogsBundle() {
  if (!invoke) return;
  const ok = await showConfirm(
    'Сбор диагностических логов',
    'Будет создан локальный ZIP-архив на Рабочем столе со статусом службы и журналами NR-BREAK.\n\nЛоги Discord исключены по умолчанию, пути профиля маскируются. Архив никуда не отправляется автоматически.',
    'Собрать архив'
  );
  if (!ok) return;
  setCheckMessage('Сбор локального архива логов...');
  try {
    const outPath = await invoke('collect_logs', { includeDiscord: false });
    setCheckMessage(`Логи сохранены: ${outPath}`, 'var(--green)');
  } catch (e) {
    setCheckMessage(`Логи: ${e}`, 'var(--red)');
  }
}

window.addEventListener('DOMContentLoaded', () => {
  document.getElementById('powerBtn').addEventListener('click', toggleBypass);
  document.getElementById('autostartToggle').addEventListener('change', toggleAutostart);
  document.getElementById('gwToggle').addEventListener('change', toggleGateway);
  document.getElementById('gwTestBtn').addEventListener('click', testGateway);
  document.getElementById('spotifyBtn').addEventListener('click', setupSpotify);
  document.getElementById('spotifyOffBtn').addEventListener('click', disableSpotify);
  document.getElementById('checkBtn').addEventListener('click', runCheck);
  document.getElementById('collectLogsBtn').addEventListener('click', collectLogsBundle);
  document.getElementById('logsBtn').addEventListener('click', () => invoke && invoke('open_logs'));
  document.getElementById('refreshBtn').addEventListener('click', refreshStatus);

  refreshStatus();
  setInterval(() => {
    if (!document.hidden) refreshStatus();
  }, 6000);

  if (invoke) {
    invoke('check_update').then(tag => {
      if (tag) {
        const bar = document.getElementById('checkBar');
        bar.textContent = '';
        const btn = document.createElement('button');
        btn.className = 'link-btn';
        btn.textContent = `Доступно обновление ${tag} — скачать на GitHub ↗`;
        btn.addEventListener('click', () => {
          invoke('open_url', { url: 'https://github.com/NasaRekkim/NR-BREAK/releases/latest' });
        });
        bar.appendChild(btn);
      }
    }).catch(() => {});
  }
});
