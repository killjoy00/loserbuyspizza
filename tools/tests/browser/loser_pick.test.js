// Whoever holds the bill picks the next game, and nobody else can.
require('./harness')(async t => {
  await t.open(3);
  await t.startMatch([1, 2, 3]);
  await t.startRound([1, 2, 3]);
  await t.endRound();
  const holder = Number(t.last.match(/ bill=P(\d)/)[1]), rival = holder % 3 + 1;
  await t.pad(rival, 'A');
  await t.see('anyone may press NEXT ROUND', /^ST round_pick.* card=0 /);
  await t.wait(800);
  await t.pad(rival, 'RIGHT', 'A');
  await t.neverSee('a rival can neither move nor pick', / card=[12] | picked=true/, 500);
  await t.pad(holder, 'RIGHT');
  await t.see('the bill holder moves', / card=1 /);
  await t.pad(holder, 'A');
  await t.see('and picks', /^ST gameplay.* round=2 /);
  await t.wait(700);
  await t.startRound([1, 2, 3]);
  await t.endRound();
  await t.pad(1, 'A');
  await t.see('pick again', /^ST round_pick/);
  await t.see('when time runs out the selected game is played', /^ST gameplay.* round=3 /, 16000);
  await t.wait(700);

  await t.key('F4');
  await t.see('P2 has the bill', /^ST round_pick.* bill=P2 /);
  await t.wait(800);
  await t.unplug(2);
  await t.see('their pad dies', / lost=\[1\] /);
  await t.pad(1, 'RIGHT');
  await t.see('then anyone may choose', / card=1 /);
  await t.pad(1, 'A');
  await t.see('and play goes on', /^ST gameplay/);
});
