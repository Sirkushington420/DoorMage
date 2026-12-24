# Testing DoorMage

## In the game

Two players on the same faction, one of them a mage. Stop at the first step that fails.

1. [ ] Both: `/door test`. No "Missing function", no "wrong ID", surnames "true"
2. [ ] Mage: prices in Settings, duty on in Work. Customer: `/door`. The mage shows up within about 5 seconds. If not, press Refresh, then `/door test` on both: "Joins / member lists / messages seen" shows which part is silent
3. [ ] One water: Take, Conjure, Invite, Trade, items fill, both accept, the bar moves on by itself
4. [ ] Arcane Intellect lands on the customer, not on the mage
5. [ ] Portal: Finish stays locked until the customer is gone
6. [ ] Both type `/reload` halfway an order. It goes on
7. [ ] Customer already in a party: "Invite mage" works
8. [ ] Portal bus with one passenger, leave early with the skip button
9. [ ] Post in Trade, in a city
10. [ ] Get into combat: the bar hides and comes back, no "action blocked" message
11. [ ] Both in an inn, far apart: "Scroll to them" works

Report problems with a `/door test` screenshot and the Lua error text (`/console scriptErrors 1` shows errors).

## In the simulator

`dev/` holds a simulated client and the test scenarios. No game needed:

```
pip install lupa
python3 dev/run.py
```

For a longer random stress run: `python3 dev/run.py . 400`
