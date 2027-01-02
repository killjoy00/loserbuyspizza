// Opens the test build in Chromium with simulated pads and reads the "ST ..." lines reporter.gd prints.
// Positions passed to click() are on the game's 1920x1080 canvas.
const fs = require('fs'), http = require('http'), path = require('path');
const { chromium } = require('playwright');

const BUILD = process.env.BUILD, SHOTS = process.env.SHOTS;
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.png': 'image/png' };
const VIEW = { width: 960, height: 540 };
const BUTTONS = { A: 0, B: 1, X: 2, Y: 3, LB: 4, START: 9, UP: 12, DOWN: 13, LEFT: 14, RIGHT: 15 };

// Runs inside the page.
function installPads() {
  const pads = [];
  navigator.getGamepads = () => pads;
  const announce = (type, gamepad) => window.dispatchEvent(Object.assign(new Event(type), { gamepad }));
  window.plugIn = (index, name, mapping) => {
    const buttons = Array.from({ length: 17 }, () => ({ pressed: false, touched: false, value: 0 }));
    pads[index] = { index, id: name, mapping, connected: true, timestamp: 0, axes: [0, 0, 0, 0], buttons };
    announce('gamepadconnected', pads[index]);
  };
  window.unplug = index => {
    const pad = pads[index];
    if (!pad) return;
    pads[index] = null;
    pad.connected = false;
    announce('gamepaddisconnected', pad);
  };
  window.setButton = (index, button, down) => {
    pads[index].buttons[button] = { pressed: down, touched: down, value: down ? 1 : 0 };
  };
}

function serve() {
  const server = http.createServer((request, response) => {
    const file = path.join(BUILD, path.basename(request.url.split('?')[0]) || 'index.html');
    fs.readFile(file, (error, data) => {
      response.writeHead(error ? 404 : 200, { 'content-type': TYPES[path.extname(file)] || 'application/octet-stream' });
      response.end(data);
    });
  });
  return new Promise(resolve => server.listen(0, () => resolve(server)));
}

module.exports = async run => {
  const name = path.basename(process.argv[1], '.test.js');
  const server = await serve();
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await browser.newPage({ viewport: VIEW });
  await page.addInitScript(installPads);
  const scriptErrors = [];
  let last = '', passed = 0, failed = 0;
  page.on('console', message => {
    const text = message.text();
    if (text.startsWith('ST ')) last = text;
    else if (/SCRIPT|ERROR/.test(text)) scriptErrors.push(text);
  });
  page.on('pageerror', error => {
    scriptErrors.push(error.stack || error.message || String(error));
  });

  // Waits, holds and timeouts all go by the game's clock, so a slow machine only makes the tests take longer.
  const gameMs = () => page.evaluate(() => window.gameMs || 0);
  const wait = async ms => {
    const end = await gameMs() + ms;
    await page.waitForFunction(end => window.gameMs >= end, end, { timeout: 60000 });
  };
  // Calls done() until it is true or ms have passed.
  async function until(ms, done) {
    const end = await gameMs() + ms, giveUp = Date.now() + ms + 60000;
    while (!done()) {
      if (await gameMs() >= end || Date.now() >= giveUp) return false;
      await page.waitForTimeout(50);
    }
    return true;
  }
  async function record(ok, what) {
    ok ? passed++ : failed++;
    if (ok) return;
    console.log(`  FAIL ${name}: ${what}\n    ${last}`);
    if (SHOTS) await page.screenshot({ path: path.join(SHOTS, `${name}-${failed}.png`) });
  }

  const t = {
    page, wait,
    get last() { return last; },
    record,
    // Waits for the state line to match.
    async see(what, pattern, ms = 5000) {
      await record(await until(ms, () => pattern.test(last)), what);
    },
    // Watches the whole time and fails if the state line ever matches.
    async neverSee(what, pattern, ms) {
      await record(!await until(ms, () => pattern.test(last)), what);
    },
    async pad(seat, ...buttons) {
      for (const button of buttons) {
        await page.evaluate(([i, b]) => setButton(i, b, true), [seat - 1, BUTTONS[button]]);
        await wait(110);
        await page.evaluate(([i, b]) => setButton(i, b, false), [seat - 1, BUTTONS[button]]);
        await wait(110);
      }
    },
    async allPress(seats, button) {
      for (const seat of seats) await t.pad(seat, button);
    },
    // The game cannot tell two 'standard' pads apart. With another mapping it goes by the vendor in the id.
    async plugIn(seat, vendor = String(seat * 1111), mapping = 'standard') {
      await page.evaluate(([i, id, mapping]) => plugIn(i, id, mapping), [seat - 1, `Pad (Vendor: ${vendor} Product: 0001)`, mapping]);
      await wait(300);
    },
    unplug: seat => page.evaluate(i => unplug(i), seat - 1),
    async key(...keys) {
      for (const key of keys) {
        await page.keyboard.down(key);
        await wait(80);
        await page.keyboard.up(key);
        await wait(350);
      }
    },
    async click(x, y) {
      await page.mouse.move(x * VIEW.width / 1920, y * VIEW.height / 1080);
      await wait(80);
      await page.mouse.down();
      await wait(80);
      await page.mouse.up();
      await wait(450);
    },
    async open(pads) {
      last = '';
      await page.goto(`http://localhost:${server.address().port}/index.html`);
      await t.see('opens on the title with PLAY selected', /^ST title focus=PLAY /, 40000);
      await wait(400);
      for (let seat = 1; seat <= pads; seat++) await t.plugIn(seat);
    },
    // From the title into round 1 with everyone on their own pad.
    async startMatch(seats) {
      await t.pad(1, 'A');
      await t.see('PLAY opens the lobby', /^ST join/);
      await wait(500);
      await t.allPress(seats, 'A'); // take a seat
      await t.allPress(seats, 'A'); // ready
      await t.see('the match starts once everyone is ready', /^ST gameplay.* round=1 /, 9000);
      await wait(700);
    },
    async startRound(seats) {
      await t.allPress(seats, 'A');
      await t.see('the round starts once everyone confirms', / run=true/);
      await wait(200);
    },
    async endRound(key = 'F2') {
      await t.key(key);
      await t.see('the round ends on the standings', /^ST standings/, 8000);
      await wait(1800); // the pizza is dealt before the button takes a press
    },
  };

  try {
    await run(t);
  } catch (error) {
    await record(false, error.stack);
  }
  if (scriptErrors.length) await record(false, scriptErrors.slice(0, 3).join('\n'));
  console.log(`${failed ? 'FAIL' : 'ok  '} browser ${name}: ${passed + failed} checks, ${failed} failed`);
  await browser.close();
  server.close();
  process.exit(failed ? 1 : 0);
};
