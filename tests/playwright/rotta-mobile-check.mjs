#!/usr/bin/env node
// Rotta: checks the dashboard the way agents use it on a phone (real touch,
// iPhone screen, several widths). It only browses and taps: opens menus,
// opens a conversation, goes back. It never sends messages or changes data,
// beyond the conversation being marked as seen, as when an agent opens it.
//
// First time (a browser window opens; sign in yourself, the session is kept
// in tests/playwright/.auth/, which git ignores):
//   npm run test:mobile -- --login
// Then, whenever needed:
//   npm run test:mobile
//
// Options (environment): ROTTA_URL (default https://atendimento.via-cargo.com),
// ROTTA_ACCOUNT (default 1), ROTTA_WIDTHS (default 320,360,390,402,430),
// ROTTA_HEADED=1 to watch it run.

import { execSync } from 'node:child_process';
import { existsSync, mkdirSync } from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const BASE = (
  process.env.ROTTA_URL || 'https://atendimento.via-cargo.com'
).replace(/\/$/, '');
const ACCOUNT = process.env.ROTTA_ACCOUNT || '1';
const WIDTHS = (process.env.ROTTA_WIDTHS || '320,360,390,402,430')
  .split(',')
  .map(Number);
const AUTH_FILE = path.join(HERE, '.auth', 'rotta-mobile.json');
const LIST_URL = `${BASE}/app/accounts/${ACCOUNT}/dashboard`;
const IPHONE_UA =
  'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';

const log = (...args) => process.stdout.write(`${args.join(' ')}\n`);

// The suite's own Playwright if installed, otherwise the global one.
const loadPlaywright = async () => {
  try {
    return await import('playwright');
  } catch {
    const root = execSync('npm root -g').toString().trim();
    const found = [
      path.join(root, 'playwright'),
      path.join(root, '@playwright', 'cli', 'node_modules', 'playwright'),
    ].find(dir => existsSync(dir));
    if (!found) {
      throw new Error(
        'Playwright not found: npm i -g playwright && npx playwright install chromium'
      );
    }
    return createRequire(import.meta.url)(found);
  }
};

// Playwright's own Chromium if it is downloaded, otherwise the Google Chrome
// already installed on the machine (nothing to download).
const launch = async (chromium, options) => {
  try {
    return await chromium.launch(options);
  } catch (error) {
    if (!String(error.message).includes("Executable doesn't exist")) {
      throw error;
    }
    return chromium.launch({ ...options, channel: 'chrome' });
  }
};

const login = async chromium => {
  mkdirSync(path.dirname(AUTH_FILE), { recursive: true });
  const browser = await launch(chromium, { headless: false });
  const page = await browser.newPage();
  await page.goto(`${BASE}/app/login`);
  log('Entre com seu usuário na janela que abriu. Aguardando até 5 minutos…');
  await page.waitForURL(/\/app\/accounts\/\d+/, { timeout: 5 * 60 * 1000 });
  await page.context().storageState({ path: AUTH_FILE });
  await browser.close();
  log(`Sessão salva em ${AUTH_FILE}`);
};

// ---- Checks that run inside the page ----

// Nothing pushes the page wider than the screen.
const pageFits = () =>
  document.documentElement.scrollWidth <= window.innerWidth + 1;

// Floating menus and pop-ups currently on screen.
const openLayers = () => {
  const found = [];
  document.body.querySelectorAll('*').forEach(el => {
    const style = getComputedStyle(el);
    if (!['absolute', 'fixed'].includes(style.position)) return;
    if (!(parseInt(style.zIndex, 10) >= 20)) return;
    if (style.display === 'none' || style.visibility === 'hidden') return;
    if (found.some(layer => layer.contains(el))) return;
    const r = el.getBoundingClientRect();
    if (r.width < 80 || r.height < 40) return;
    if (
      r.right <= 0 ||
      r.left >= window.innerWidth ||
      r.top >= window.innerHeight
    )
      return;
    found.push(el);
  });
  return found.map(el => {
    const r = el.getBoundingClientRect();
    return {
      left: r.left,
      right: r.right,
      panel:
        r.width >= window.innerWidth - 1 ||
        r.height >= window.innerHeight * 0.8,
    };
  });
};

// The conversation view, right after it opens.
const conversationState = () => {
  const active = document.activeElement;
  const list = document.querySelector('.rotta-message-list');
  const actions = document.querySelector(
    '.rotta-conversation-header .actions--container'
  );
  const rows = actions
    ? new Set(
        [...actions.children]
          .map(child => child.getBoundingClientRect())
          .filter(r => r.width > 0)
          .map(r => Math.round(r.top))
      ).size
    : 0;
  const floating = document.querySelector(
    '.rotta-sidepanel-switch--contact-only'
  );
  const smallTargets = [
    ...document.querySelectorAll(
      '.rotta-conversation-header button, .reply-box button'
    ),
  ]
    .filter(button => {
      const r = button.getBoundingClientRect();
      if (!r.width || button.classList.contains('truncate')) return false;
      return r.width < 32 || r.height < 32;
    })
    .map(button =>
      (button.getAttribute('aria-label') || button.innerText || '?')
        .trim()
        .slice(0, 20)
    );
  return {
    keyboardOpensOnItsOwn: !!(
      active &&
      (active.isContentEditable || /INPUT|TEXTAREA/.test(active.tagName))
    ),
    threadSlidesSideways: list
      ? list.scrollWidth > list.clientWidth + 1 ||
        !getComputedStyle(list).touchAction.includes('pan-y')
      : true,
    headerActionRows: rows,
    floatingButtonCoversText: !!(
      floating && getComputedStyle(floating).display !== 'none'
    ),
    smallTargets,
  };
};

// ---- One screen width ----

const tapCenter = async (page, locator) => {
  const box = await locator.boundingBox();
  await page.touchscreen.tap(box.x + box.width / 2, box.y + box.height / 2);
};

const cardBelow = async (page, minTop) => {
  const cards = page.locator('.rotta-card');
  const count = await cards.count();
  for (let i = 0; i < count; i += 1) {
    // eslint-disable-next-line no-await-in-loop
    const box = await cards.nth(i).boundingBox();
    if (box && box.y > minTop && box.y + box.height < 800) return cards.nth(i);
  }
  return null;
};

const openList = async page => {
  await page.goto(LIST_URL);
  if (page.url().includes('/login')) {
    throw new Error('sessão expirou: rode de novo com --login');
  }
  await page.locator('.rotta-card').first().waitFor({ timeout: 30000 });
};

// Each menu in the list header opens on screen, and a tap outside it only
// closes it: it must not open the conversation underneath.
const checkListMenus = async (page, width, fail) => {
  const buttons = page.locator(
    '.rotta-list-header button[aria-haspopup], .rotta-list-header button:has([class*="i-lucide-list-filter"]), .rotta-list-header button:has([class*="i-lucide-arrow-up-down"])'
  );
  const total = Math.min(await buttons.count(), 3);
  for (let i = 0; i < total; i += 1) {
    /* eslint-disable no-await-in-loop */
    const button = buttons.nth(i);
    if (await button.isVisible()) {
      await tapCenter(page, button);
      await page.waitForTimeout(500);
      const menu = (await page.evaluate(openLayers)).find(l => !l.panel);
      if (menu) {
        if (menu.left < 0 || menu.right > width) {
          fail(
            `menu ${i + 1} da lista sai da tela (${Math.round(menu.left)}..${Math.round(menu.right)})`
          );
        }
        const card = await cardBelow(page, 420);
        if (card) {
          await tapCenter(page, card);
          await page.waitForTimeout(1200);
          if (page.url().includes('/conversations/')) {
            fail(`toque fora do menu ${i + 1} abriu a conversa de baixo`);
            await openList(page);
          }
        }
      }
    }
    /* eslint-enable no-await-in-loop */
  }
};

const checkConversation = async (page, fail) => {
  const card = await cardBelow(page, 200);
  await tapCenter(page, card);
  await page.waitForURL(/\/conversations\/\d+/, { timeout: 10000 });
  await page.locator('.rotta-message-list').waitFor();
  await page.waitForTimeout(1500);

  const state = await page.evaluate(conversationState);
  if (state.keyboardOpensOnItsOwn) fail('conversa: o teclado abre sozinho');
  if (state.threadSlidesSideways) {
    fail('conversa: os balões deslizam para o lado');
  }
  if (state.headerActionRows > 1) {
    fail('conversa: as ações do topo quebram em 2 linhas');
  }
  if (state.floatingButtonCoversText) {
    fail('conversa: botão flutuante cobre o texto');
  }
  if (state.smallTargets.length) {
    fail(`conversa: botões pequenos: ${state.smallTargets.join(', ')}`);
  }
  if (!(await page.evaluate(pageFits))) {
    fail('conversa: a página fica mais larga que a tela');
  }
};

// "Voltar" returns to the list, and the phone's back does not reopen it.
const checkBack = async (page, fail) => {
  const historyBefore = await page.evaluate(() => window.history.length);
  await tapCenter(page, page.locator('.rotta-back-button'));
  await page.waitForTimeout(1200);
  if (page.url().includes('/conversations/')) {
    fail('Voltar não voltou para a lista');
  }
  if ((await page.evaluate(() => window.history.length)) > historyBefore) {
    fail('Voltar criou uma página nova no histórico');
  }
  await page.evaluate(() => window.history.back());
  await page.waitForTimeout(1200);
  if (page.url().includes('/conversations/')) {
    fail('o voltar do celular reabriu a conversa');
  }
};

const checkWidth = async (browser, width) => {
  const failures = [];
  const fail = message => failures.push(message);
  const context = await browser.newContext({
    storageState: AUTH_FILE,
    viewport: { width, height: 844 },
    isMobile: true,
    hasTouch: true,
    deviceScaleFactor: 3,
    userAgent: IPHONE_UA,
  });
  const page = await context.newPage();
  try {
    await openList(page);
    if (!(await page.evaluate(pageFits))) {
      fail('lista: a página fica mais larga que a tela');
    }
    await checkListMenus(page, width, fail);
    await checkConversation(page, fail);
    await checkBack(page, fail);
  } catch (error) {
    fail(`erro: ${error.message.split('\n')[0]}`);
  } finally {
    await context.close();
  }
  return failures;
};

const main = async () => {
  const { chromium } = await loadPlaywright();
  if (process.argv.includes('--login')) {
    await login(chromium);
    return;
  }
  if (!existsSync(AUTH_FILE)) {
    log('Sem sessão salva. Rode antes: npm run test:mobile -- --login');
    process.exit(2);
  }
  const browser = await launch(chromium, {
    headless: !process.env.ROTTA_HEADED,
  });
  let problems = 0;
  // Widths run one after another, sharing the signed-in session.
  for (let i = 0; i < WIDTHS.length; i += 1) {
    // eslint-disable-next-line no-await-in-loop
    const failures = await checkWidth(browser, WIDTHS[i]);
    problems += failures.length;
    log(
      failures.length
        ? `✗ ${WIDTHS[i]}px\n${failures.map(f => `    - ${f}`).join('\n')}`
        : `✓ ${WIDTHS[i]}px`
    );
  }
  await browser.close();
  log(problems ? `\n${problems} problema(s).` : '\nTudo certo no celular.');
  process.exit(problems ? 1 : 0);
};

main().catch(error => {
  log(error.message);
  process.exit(2);
});
