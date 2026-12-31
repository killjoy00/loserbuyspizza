// A tie for last on the final round, the tiebreaker, the finale and a rematch.
require('./harness')(async t => {
  await t.open(3);
  await t.startMatch([1, 2, 3]);
  await t.key('F5');
  await t.startRound([1, 2, 3]);
  await t.endRound('F6');
  await t.see('P1 and P2 are tied for last', / hist=1 .* tiebreak=true/);
  await t.pad(1, 'A');
  await t.see('straight into the tiebreaker, without a pick', /^ST gameplay.* tiebreak=true/);
  await t.see('with only those two', / in=\[1, 2\]/);
  await t.wait(700);
  await t.key('F3');
  await t.see('finale', /^ST finale focus=REMATCH/);
  await t.wait(2600);
  await t.pad(1, 'A');
  await t.see('a rematch starts over', /^ST gameplay.* round=1 hist=0 /);
  await t.wait(700);
  await t.key('F3');
  await t.see('finale', /^ST finale/);
  await t.wait(600);
  await t.pad(1, 'B');
  await t.see('B goes to the menu', /^ST title/);
});
