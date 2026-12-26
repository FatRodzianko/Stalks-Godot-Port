# Manual testing

What a person has to check by hand, why, and what counts as a failure.

Keep this open on screen while testing. It is written to be worked through in
order.

## Sections

Click a letter to jump to that section. A new section needs its own
`<a id="section-xx"></a>` line above its heading and a link added here.

[A](#section-a) · [B](#section-b) · [C](#section-c) · [D](#section-d) · [E](#section-e) · [F](#section-f) · [G](#section-g) · [H](#section-h) · [I](#section-i) · [J](#section-j) · [K](#section-k) · [L](#section-l) · [M](#section-m) · [N](#section-n) · [O](#section-o) · [P](#section-p) · [Q](#section-q) · [R](#section-r) · [S](#section-s) · [T](#section-t) · [U](#section-u) · [V](#section-v) · [W](#section-w) · [X](#section-x) · [Y](#section-y) · [Z](#section-z)

[AA](#section-aa) · [AB](#section-ab) · [AC](#section-ac) · [AD](#section-ad) · [AE](#section-ae) · [AF](#section-af) · [AG](#section-ag) · [AH](#section-ah) · [AI](#section-ai) · [AJ](#section-aj) · [AK](#section-ak) · [AL](#section-al) · [AM](#section-am) · [AN](#section-an) · [AO](#section-ao) · [AP](#section-ap) · [AQ](#section-aq) · [AR](#section-ar) · [AS](#section-as) · [AT](#section-at) · [AU](#section-au) · [AV](#section-av) · [AW](#section-aw) · [AX](#section-ax) · [AY](#section-ay) · [AZ](#section-az)

[BA](#section-ba) · [BB](#section-bb) · [BC](#section-bc) · [BD](#section-bd) · [BE](#section-be) · [BF](#section-bf) · [BG](#section-bg) · [BH](#section-bh) · [BI](#section-bi) · [BJ](#section-bj) · [BK](#section-bk) · [BL](#section-bl) · [BM](#section-bm) · [BN](#section-bn) · [BO](#section-bo) · [BP](#section-bp) · [BQ](#section-bq) · [BR](#section-br) · [BS](#section-bs) · [BT](#section-bt) · [BU](#section-bu) · [BV](#section-bv) · [BW](#section-bw) · [BX](#section-bx) · [BY](#section-by) · [BZ](#section-bz) · [CA](#section-ca) · [CB](#section-cb) · [CC](#section-cc) · [CD](#section-cd) · [CE](#section-ce) · [CF](#section-cf) · [CG](#section-cg) · [CH](#section-ch) · [CI](#section-ci) · [CJ](#section-cj) · [CK](#section-ck) · [CL](#section-cl) · [CM](#section-cm) · [CN](#section-cn) · [CO](#section-co) · [CP](#section-cp) · [CQ](#section-cq) · [CR](#section-cr) · [CS](#section-cs) · [CT](#section-ct) · [CU](#section-cu) · [CV](#section-cv) · [CW](#section-cw) · [CX](#section-cx) · [CY](#section-cy)

---

## Why anything is manual at all

436 automated tests already cover the economy, the year pipeline, the loan
rules, every screen, and a real host and client exchanging RPCs. Do not re-test
any of that by hand — if it were broken, the suite would be red.

Three things the suite **cannot** reach, and they are the only reasons to do
this:

1. **Two separate computers.** The suite runs two peers in one process. A
   second machine introduces a real network, a firewall, and two copies of the
   game that were built rather than run from source.
2. **Steam's relay.** The suite must pass on a machine with no Steam client at
   all, so it never calls Steam. Two accounts on two machines have played
   through Steam since 2026-11-15; sections B6 to B8 record those runs.
3. **Whether any of it feels right.** Nothing automated has an opinion about
   layout, wording, or a screen that looks frozen when it is waiting.

---

<a id="section-a"></a>

## Test A — two machines, no Steam

**What this tests:** that the game is playable between two real computers at
all. The network, the firewall, the exported build, and every piece of
gameplay as experienced by two people.

**What it does not test:** Steam. Nothing in this test touches it, and Steam
does not need to be running.

**Do this one first.** If it fails, the problem is the game or the network. If
it passes and Test B fails, the problem is specifically Steam. Running Steam
first conflates the two and you learn less from a failure.

### Setup

1. Copy the whole `stalks-build` folder to the second machine. All five files
   — the `.exe` alone will not run.
2. On the machine that will host, find its address. From the project folder:

   ```
   & "..\Godot_v4.7.2-stable_win64\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --script res://tools/lan_check.gd
   ```

   It prints the address to type, and alternatives if the first does not work.
3. Launch the game on both machines.

### A1. Connecting

| Step | Expected |
|---|---|
| Host: **CREATE GAME** → **HOST LOCALLY** | Lobby screen. Subtitle names an address and port. |
| Guest: **JOIN**, type that address, **Join** | Guest reaches the lobby; both players listed on both screens. |

**Windows will probably ask to allow the game through the firewall the first
time it listens. That prompt must be allowed** or nothing will connect, and the
failure is silent.

**Failure signs:** guest never reaches the lobby; host's list stays at one
player; guest sits on "Joining...". Nearly always the wrong address of several,
or the firewall prompt dismissed.

### A2. The lobby

| Step | Expected |
|---|---|
| Guest presses **READY** | Guest's row shows READY on *both* screens. Host's status stops naming them. |
| Host presses **START** before the guest is ready | Nothing. The button is disabled; the status says who it is waiting for. |
| Host presses the **X** on the guest's row | Guest is returned to the menu with a reason. Host's list drops to one. |

The guest rejoins after that last one; it is the kick test.

**Failure signs:** readiness not crossing between machines; Start working while
somebody is unready; a kicked player left sitting in the lobby.

### A3. Starting

| Step | Expected |
|---|---|
| Both in lobby, guest ready, host presses **START** | **Both** reach the playing board. Year 0. |

**Failure signs:** host reaches the board and the guest does not, or the guest's
board is blank. This exact bug happened once and was fixed (decisions.md D50) —
worth confirming it stays fixed.

### A4. The board at year 0

Year 0 is deliberately inert: no trading until year 1. What should still work:

| Step | Expected |
|---|---|
| Either player presses **Ready for New Year** | Button becomes "Waiting...". Their dot turns green in the other player's rankings. The status names who it waits for. |
| Press it again | Un-readies. Button returns to "Ready for New Year". |
| Both ready | Year 1 arrives on both screens together. |

**Failure signs:** pressing Ready changes nothing on screen. That was a real bug
(D51) and is the thing most likely to feel broken rather than look broken.

### A5. Trading

| Step | Expected |
|---|---|
| Guest buys 3 of a stalk | Guest's cash drops, holding appears. |
| Look at the host's rankings | Guest's **net worth does not change.** |
| Guest's own net worth, on their own screen | Also unchanged. |
| Look at the host's view of the guest's **cash** | It must **not** match. Cash is private. |
| Guest types a quantity, host buys something meanwhile | Guest's typed quantity is still there. |
| Guest tries to buy far more than they can afford | Refused, with a reason on screen. Nothing bought. |

**Why net worth must not move.** Buying converts cash into shares at that
moment's price, so nothing is gained or lost by the act of buying — net worth
is cash plus holdings valued at the current price. It moves when **prices**
move, at the end of a year. A net worth that drops when you buy would mean the
host was subtracting the cash without counting the shares.

*(This table previously said net worth changes on a buy. It was wrong, and the
owner caught it in play. Corrected here rather than quietly: a test document
that states a wrong expectation will have somebody chasing a bug that is not
there, or waving through one that is.)*

**Failure signs:** net worth moving on a trade; a rival's exact cash visible; a
typed quantity vanishing when somebody else trades; a refusal with no message.

### A6. A year with both players

| Step | Expected |
|---|---|
| Both ready up | Year advances on both. |
| Compare every stalk price on the two screens | Identical. |
| Compare the event text | Identical. |

**Failure signs:** any price differing between machines. That would mean a
client computing economics instead of receiving them, which the whole design
forbids.

### A7. Yeehaw

| Step | Expected |
|---|---|
| Host presses **Can I Get a Yeehaw?** | Guest's button becomes **Give Yeehaw**. Host's goes gray. Both see a message naming the asker. |
| Guest presses **Give Yeehaw** | Both see a message saying who gave it to whom. Both buttons return to asking. |

**Failure signs:** the other player's button not changing; no message on the
guest's screen. Both were real bugs (D54).

There is **no sound yet** — that is Phase 7. Silence is correct.

### A8. Loans

Needs year 2 or later.

| Step | Expected |
|---|---|
| Open **LOANS**, borrow the maximum | Panel closes. Message says how much, and that the first payment is next year. |
| Open it again | "Pay minimum" is grayed, with a tooltip saying why. The warning says nothing is due yet. |
| Try to borrow more than allowed | Panel stays open with the reason **inside** it. |
| Next year, press **Ready** without paying | A confirmation appears naming the penalty. |
| Choose **Pay first** | The loan panel opens. |
| Look under the **LOAN** button | The minimum payment is shown there, and matches the panel. |
| Press **Escape** with the loan panel open | The panel closes. Nothing asks about leaving the game. |

**Failure signs:** panel staying open after a successful borrow; a refusal with
no visible reason; readying up with a payment due asking nothing; the minimum
under the button disagreeing with the panel.

### A8a. Sound and the volume control

One machine, no Steam, no second player.

One step per line, in order. Sub-steps belong to the step above them.

1. Start a single-player game.
2. Advance a year.
   - **Two** clips together: a bull pair or a bear pair, never one sound.
3. Keep advancing until a stalk goes bankrupt.
   - Breaking glass **and** a scream.
   - Once for the year, however many stalks went under. Two in one year is
     uncommon in play — the once-per-year rule is covered by
     `test_audio_service.gd` rather than by hand.
4. Give a yeehaw. (Needs a second player. Skip it if you are alone.)
   - The yeehaw clip.
5. Return to the title screen and open **SETTINGS**.
   - A **Sound** slider.
   - No "Your name" field.
6. Drag the slider from one end to the other without letting go.
   - The percentage follows your finger.
   - **No sound at all while you are dragging.**
7. Let go, wait for the clip to start, and immediately drag again.
   - The clip stops the moment the drag begins.
   - It does **not** ride the volume up and down as you drag.
8. Let go.
   - One clip, at the volume you landed on.
9. Click once on the far left of the slider track.
   - One clip, and the previous one cut off if it was still sounding.
10. Set the slider to 0, start a game, advance a year.
    - Silence, not a faint sound.
11. Quit, relaunch, open **SETTINGS**.
    - The slider is where you left it.

**Failure signs:** one clip where there should be two; a bankruptcy sounding
once per stalk rather than once per year; clips overlapping into an echo, which
is the fault D74 was amended for; the volume forgotten between runs.

### A8b. The bottom bar holds still

| Step | Expected |
|---|---|
| Note where the bottom bar's top edge is at year 0 | — |
| Advance a year and look again | Exactly the same place. |
| Take a loan and let a payment fall due | Still the same place. |

**Failure signs:** the boards jumping up or down by a line as the text in the
bar gets shorter or longer. See decisions.md D63.

### A8c. Getting out

| Step | Expected |
|---|---|
| Mid-match, press **Escape** | "Leave the game and go back to the title screen?" |
| Choose **Keep playing** | Back to the board, match untouched. |
| Press **Escape**, choose **Leave** | Title screen. |
| On the title screen, press **Escape** | Nothing happens. |

**Failure signs:** no way out but closing the window — which is what this
replaces. Escape offering to leave while a panel is open (it should shut the
panel instead).

### A8d. Resolution and fullscreen

Nothing here has been seen running. These steps are the first look.

1. Start the game.
2. Check that it opens **fullscreen**, filling the screen.
3. Check that the picture is not stretched out of shape.
4. If your monitor is not 16:9, check there are even black bars and no
   distortion.
5. Press **Escape** to reach the title screen if the game opened elsewhere.
6. Click the **SETTINGS** tab.
7. Check there is a **Resolution** dropdown and a **Fullscreen** tick box.
8. Open the Resolution dropdown.
9. Check every entry is 16:9 and none is larger than your monitor.
10. Select **1280 x 720**.
11. Check the picture changes immediately.
12. Check a "Keep this display setting?" prompt appears with a countdown.
13. Do nothing for fifteen seconds.
14. Check the display goes back to what it was by itself.
15. Select **1280 x 720** again.
16. Click **Keep it**.
17. Check the prompt closes and the display stays.
18. Untick **Fullscreen**.
19. Click **Keep it**.
20. Check the game is now a 1280x720 window, centered.
21. Try to drag the window's edge or corner to resize it.
22. Check it cannot be resized.
23. Drag the window by its title bar.
24. Check the picture does not jump in size while dragging.
25. Close the game.
26. Start it again.
27. Check it opens as a 1280x720 window, not fullscreen.
28. Open **SETTINGS** and move the volume slider.
29. Close the game, start it again, and check it is **still** a 1280x720
    window — changing the volume must not reset the display.
30. Set the resolution back to the largest on the list and tick Fullscreen.

27a. Tick **Fullscreen** and check the Resolution dropdown grays out.
27b. Untick it and check the dropdown becomes usable again.

**Known broken as of 2026-11-16, left deliberately — do not re-report:**

- The resolution does nothing in fullscreen. The game draws at 640 x 360 and
  stretches, whatever is selected.
- A 2560 x 1440 monitor is not offered 2560 x 1440, because the list is capped
  on the taskbar-free height.

Steps 8 to 17 and 20 to 29 therefore only mean something in windowed mode.
See decisions.md D85.

### A8e. Getting out of the game

1. Start the game and reach the title screen.
2. Check there is a **QUIT TO DESKTOP** button at the bottom of the panel.
3. Click it.
4. Check the game closes.
5. Start the game again and begin a single-player match.
6. Press **Escape**.
7. Check a **PAUSED** panel appears with **BACK TO THE GAME**, **SETTINGS**,
   **LEAVE TO TITLE SCREEN** and **QUIT TO DESKTOP**.
8. Click **SETTINGS**.
9. Check it holds Sound, Resolution and Fullscreen, the same as the title
   screen.
10. Move the Sound slider.
11. Check no sound clip plays while you move it.
12. Press **Escape**.
13. Check it goes back to the four buttons rather than closing altogether.
14. Press **Escape** again.
15. Check the panel closes and the board is still there.
16. Press **Escape** once more.
17. Click **LEAVE TO TITLE SCREEN**.
18. Check it asks before leaving.
19. Click the cancel option.
20. Check you are still in the match.
21. Press **Escape**, click **LEAVE TO TITLE SCREEN**, and confirm it this time.
22. Check you are on the title screen.
23. Begin another match, press **Escape**, and click **QUIT TO DESKTOP**.
24. Check it **asks before closing**, the way LEAVE TO TITLE SCREEN does, and that the pause panel gets out of the way behind the question.
25. Click the cancel option.
26. Check you are still in the match, with the board as you left it.
27. Press **Escape**, click **QUIT TO DESKTOP**, and confirm it this time.
28. Check the game closes.
29. Start the game again and, from the title screen, click **QUIT TO DESKTOP**.
30. Check it closes **without** asking - there is no match to lose from there.
31. Start the game again, begin a match, and click the window's X.
32. Check it closes without asking (D71 - a confirmation in front of a window that is already going is an argument with somebody who has finished).

**Steps 24-32 were added on 2026-11-19**, after the owner met the fault in play:
QUIT TO DESKTOP sat two buttons under one that asks and closed the game on the
press. The three cases above are deliberately not the same, and D117 says why.

### A8h. The studio splash

1. Start the game.
2. Check the Glacial Lake Studios logo appears before the title screen.
3. Check it fades in rather than appearing at once.
4. Check it does not move or grow at all.
5. Check it sits in the middle with a black border all the way round.
6. Check it fades out rather than cutting.
7. Check the title screen follows it.
8. Check the whole thing takes roughly four and a half seconds, with the
   fade in the slowest part of it.
9. Start the game again and press a key while the logo is showing.
10. Check it disappears immediately and the title screen appears.
11. Start the game again and click the mouse while the logo is showing.
12. Check that skips it too.
13. Start the game with `--host` on the command line.
14. Check there is no logo and it goes straight into hosting.

**What to look at, not just click through:** the logo is drawn at exactly twice
its own size, so its pixels should be clean squares with no soft edges and no
uneven rows. It moved in the first version and that is why it does not now -
see decisions.md D93.

### A8i. The CRT effect

1. Start the game.
2. Click SETTINGS.
3. Check there is a row labeled CRT with an unticked box beside it.
4. Tick the box.
5. Check the picture changes the moment you tick it, with no confirmation
   prompt and no countdown.
6. Check the corners of the screen are darker than the middle.
7. Check straight edges near the edges of the screen bow outwards slightly.
8. Check there is faint horizontal banding across the dark background.
9. Check the text is still readable.
10. Click SINGLE PLAYER and start a game.
11. Check the effect is still on during the match.
12. Press Escape.
13. Check the pause menu is drawn through the effect like everything else.
14. Click SETTINGS on the pause menu.
15. Check the CRT box is ticked there too.
16. Untick it.
17. Check the picture goes back to normal at once.
18. Quit the game and start it again.
19. Open SETTINGS and check the box is still unticked.
20. Tick it, quit the game, and start it again.
21. Check the game comes back with the effect already on.

**Straight lines are the thing to watch.** A long horizontal line - the top of
the stalk list, the border of the bottom panel - should stay a single
unbroken line across the whole screen. If it breaks into little steps, the
shader's sampling has gone back to nearest; if its text goes soft in patches
instead, it has gone to plain linear. Both of those shipped once and both were
reported from play. The logo on the splash screen is the other place to look,
since it is the one large picture in the game rather than text: its left and
right edges should be clean.

**What to look at, not just click through:** the effect should be visible but
should not make anything unreadable. If you cannot tell the difference between
ticked and unticked at all, that is a fault and not subtlety — the first build
had a scanline pattern that canceled itself out exactly, and it looked like a
tasteful effect rather than like nothing. Tick and untick it twice while
watching one line of text.

**Known, and not a fault:** the development overlay in the top-left corner is
*not* drawn through the effect. It is above it on purpose. A release build has
no overlay at all.

**The scanlines should be stronger in dark areas than across bright text**
(D341). Look at a dark panel background: faint horizontal lines. Look at a
bright white or green word: the lines across it should be much fainter. If the
lines look equally strong everywhere, the beam scanlines are not running.

**If you want to change how strong it is**, every knob is a `uniform` in
`src/ui/crt_screen.gdshader` — curvature, vignette width, bleed amount and
falloff, scanline count and strength, beam width, noise, glow threshold and
strength. **The value that counts is the one in `src/ui/crt_screen.tres`**, the
material, which lists every knob and overrides the shader's defaults (D341).
Change both files, so they keep agreeing.

### A8p. Jiggle Physics

1. Start the game.
2. Click SETTINGS.
3. Check there is a row labeled Jiggle Physics, after the CRT row.
4. Check its box is unticked and its slider is greyed out.
5. Click anywhere on the screen.
6. Check nothing wobbles.
7. Tick the Jiggle Physics box.
8. Check the slider is no longer greyed out.
9. Click the News caption.
10. Check the News row sways sideways for a moment, and nothing far from it
    moves.
11. Click the News caption again, to tick it back.
12. Check the rows just above and below the News row sway a little too: that
    is the neighbors swaying.
13. Check everything settles within about half a second, exactly as it was.
14. Drag the Jiggle Physics slider to 100%.
15. Check the slider itself sways while it moves.
16. Click the News caption twice, to tick and untick it.
17. Check the sway is larger than before.
18. Drag the slider to 0%.
19. Click the News caption twice.
20. Check nothing sways.
21. Drag the slider back to 50%.
22. Click SINGLE PLAYER and start a game.
23. Scroll the mouse wheel over the stalk list.
24. Check the whole stalk list sways, and anything far from the pointer does
    not.
25. Press Escape.
26. Click the pause menu's settings.
27. Check the Jiggle Physics box is ticked and the slider shows 50%.
28. Click the News caption twice.
29. Check the News row sways while the game is paused.
30. Tick the CRT box.
31. Check the CRT row sways inside the tube's curve.
32. Untick the CRT box.
33. Untick the Jiggle Physics box.
34. Check the slider greys out.
35. Quit the game and start it again.
36. Open SETTINGS.
37. Check the Jiggle Physics box is still unticked.

**Known, and not a fault:** a second click made while the picture is still
moving lands where the control really is, not where it appears. The wobble is
the picture only (decisions.md D433, D434). A click on a large panel or on
empty space sways only the elements near it, if any; that is on purpose. When
a click opens a pop-up, the elements behind it finish their sway and bend the
pop-up's edge for that half second. The development overlay in the top-left
corner does not wobble, for the same reason it is not drawn through the CRT
effect.

### A8q. Colorblind Mode

1. Start the game.
2. Click SETTINGS.
3. Check there is a row labeled Colorblind Mode, after the CRT row.
4. Check its box is unticked.
5. Click SINGLE PLAYER.
6. Set the Game dropdown to StalkleHeads.
7. Start the game.
8. Click Ready for New Year until the year is 5.
9. Close the news.
10. Click COMPANY.
11. Click PRICE.
12. Check the bars for falling years are salmon.
13. Press Escape.
14. Click the pause menu's settings.
15. Tick Use colorblind colors.
16. Click BACK.
17. Press Escape.
18. Check the bars for falling years are now magenta.
19. Check the bars for rising years are still green.
20. Click RANKINGS.
21. Check the dot under READY is magenta.
22. Press Escape.
23. Click the pause menu's settings.
24. Tick the CRT box.
25. Check the picture curves and the magentas are still there.
26. Untick the CRT box.
27. Untick Use colorblind colors.
28. Click BACK.
29. Press Escape.
30. Check the bars are salmon and green again.
31. Tick Use colorblind colors again, the same way.
32. Quit the game and start it again.
33. Click SETTINGS.
34. Check Use colorblind colors is still ticked.

**Known, and not a fault:** other red text, such as an event's headline, turns
magenta too (decisions.md D456).

### A8r. The PERFORMANCE tab

One machine. What it should look like is in ui-reference.md, "PERFORMANCE"
(decisions.md D458).

1. Start the game.
2. Click SINGLE PLAYER.
3. Choose StalkleHeads.
4. Start the game.
5. Click PERFORMANCE.
6. Check the table says None and both charts say they start once a year has been played.
7. Click EXCHANGE.
8. Click Ready for New Year.
9. Close the NEWS panel.
10. Buy 10 of any company.
11. Rest the mouse on that company in HOLDINGS, on the right.
12. Check the hover says what you paid each, and a gain of $0.
13. Click Ready for New Year.
14. Close the NEWS panel.
15. Click PERFORMANCE.
16. Check the company has a line, with its cost and what it is worth now.
17. Rest the mouse on each heading and check it explains itself.
18. Click the TOTAL heading twice and check the small arrow turns over.
19. Click BY INDUSTRY.
20. Check the company's industry has a line and the Total line has not changed.
21. Click PAID VS WORTH.
22. Check the chart's lines are now named Worth and Paid.
23. Click BY STALK.
24. Click the company's line.
25. Check its Company page opens.
26. Sell all 10 there.
27. Click PERFORMANCE.
28. Check the line is still there, with HELD 0 and a figure under SOLD.
29. Rest the mouse on year 2 of STALK GAINS, BY YEAR.
30. Check the hover gives Prices, Dividends and Total, and the first two add up to the
    third.

### A8j. The window, the picture inside it, and where clicks land

The game is drawn at 640x360 and enlarged by a whole number to fit the window
(decisions.md D96). Nothing in the suite can check that clicks still land where
they look like they do, so that is step one.

1. Start the game.
2. Click **SINGLE PLAYER**, then **JOIN GAME**, then **SETTINGS**.
3. Check each tab responds to the click on the tab itself, not beside it.
4. Open the resolution dropdown.
5. Check the list appears directly under the dropdown, not somewhere else.
6. Check the list is the same chunky size as the rest of the interface, not
   small and sharp.
7. Check the list contains no 960 x 540 and no 1600 x 900.
8. Pick 1280 x 720.
9. Check the game fills the window exactly, with no black border.
10. Hover the mouse over a disabled button until its tooltip appears.
11. Check the tooltip appears beside the button and matches the interface.
12. Start a game and buy some shares.
13. Check every button and text field responds where you click it.

**What to look at, not just click through:** a click landing a few pixels from
where you aimed is the failure this is for, and it shows up at the edges of the
window before it shows up in the middle.

### A8k. Black bars, and when they are expected

1. Set the game to windowed at 1280 x 720 and check there are no bars.
2. Set it to 1920 x 1080 if the monitor allows it and check the same.
3. Switch to fullscreen.
4. On a 1920x1080, 2560x1440 or 3840x2160 monitor, check there are no bars.
5. On a 16:10 monitor (1920x1200, 2560x1600, or a Steam Deck at 1280x800),
   check there are bars above and below and none at the sides.
6. Check the picture is centered rather than pushed to one edge.
7. Check the resolution dropdown is grayed out while fullscreen is ticked.

**Expected, not a fault:** bars on all four sides on a monitor whose width is
not 1280, 1920, 2560 or 3840 — a 1366x768 laptop shows a 1280x720 picture with
a border. That is the price of every pixel being the same size square.

### A8f. The rebuilt title screen

1. Start the game.
2. Check the top of the panel reads **SINGLE PLAYER**, **HOST ONLINE**,
   **JOIN GAME**, **SETTINGS**.
3. Check **SINGLE PLAYER** is the one already selected.
4. Click each of the four in turn.
5. Check the panel stays exactly the same size on all four.
6. Check the title text does not move as you click between them.
7. Check the **QUIT TO DESKTOP** button does not move either.

**7a to 7e check that the title screen does not move when it says something.**
It used to: the message was a row inside the centered column, so showing one
pushed the title up and the quit button down (D126). The hard part of checking
it is that the message you normally see - "Creating a lobby..." while an online
game is being made - is gone before you can look at it, because the lobby
screen replaces the title screen the moment the lobby exists. A failed join is
the way round that: it leaves a message on the title screen and goes nowhere,
so it stays up for as long as you like.

7a. Note where the title text starts, and where the bottom edge of **QUIT TO DESKTOP** is.
7b. Find the small **DEV** panel in the top-left corner of the window. It has a Host box, a Port box, and **HOST** and **JOIN** buttons.
7c. Leave Host and Port exactly as they are and click **JOIN**. Nothing is hosting at that address, so it will fail - that is the point.
7d. Check a red message about not reaching the host appears along the very bottom of the window, **below** QUIT TO DESKTOP rather than across it.
7e. Check the title text and QUIT TO DESKTOP are exactly where they were in 7a.
8. Click **SINGLE PLAYER**.
9. Check there is a **Your name** field.
10. Check there is no game name, no max players and no invite-only control.
11. Click **HOST ONLINE**.
12. Check **Your name** is gone.
13. Check there is a **Game name**, a **Max players** and an **Invite only**
    control.
14. Check **Max players** starts at 4.
15. Check the years, starting cash, loans and seed controls are the same on
    both panels.
15a. Type 1234 into starting cash and check it stays 1234 rather than
     rounding to 1200.
15b. Type 70000 and check it is held at 69420.
15c. Type 1 and check it is raised to 150.
16. Check the button at the bottom reads **HOST ONLINE** here and **START** on
    the Single Player panel.
17. Click **JOIN GAME**.
18. Check the lobby list is already loading, with no button to press first.
18a. Check there is no noticeable pause before the panel appears - Steam is
     started at launch now, not on this click.
19. Check there is a search box and a **REFRESH** button.
20. Check there is no address or port field anywhere on the title screen.
21. Look at the top-left corner of the window.
22. Check there is a small **DEV** panel with Host, Port, and HOST and JOIN
    buttons.
22a. Click into its **Host** field and type something.
22b. Check the field accepts the typing - it must not be behind the title
     screen.
23. Press **F1**.
24. Check the development panel disappears, leaving the title screen clear.
25. Press **F1** again and check it comes back.
26. Click **SETTINGS**.
27. Check it holds Sound, Resolution and Fullscreen.
28. Change the resolution.
29. Check the "Keep this display setting?" prompt is in the game's own font and
    colors, not a plain white system dialog.

**With a second Steam account hosting**, in Test B:

29a. Have the other account host a game with a year limit and starting cash
     that are not the defaults, and loans on.
30. Open **JOIN GAME** and check the search box is **below** the list.
30a. Check their row shows the year limit, "Start" and the starting cash, and "Loans".
30b. Have them host again with loans off and check the row says "No loans".
31. Check their game is listed.
32. Type part of their lobby name into the search box.
33. Check the list narrows as you type.
34. Clear the search box.
35. Check the whole list comes back.
36. Type something that matches nothing and check it says so.
37. Click **REFRESH** with text still in the search box.
38. Check the filter is still applied and the list is not stale.

### A8g. The final board, after the match

1. Play a short single-player game through to the end.
2. Check the result screen appears.
3. Check there is a **View board** button beside Main menu and Play again.
4. Click **View board**.
5. Check the board comes back with the final prices.
6. Check your holdings are still listed as they ended.
7. Check the rankings show the final net worth of every player.
8. Check the bottom bar button reads **BACK TO RESULTS**.
9. Try to buy a stalk.
10. Check it is refused - the match is over.
11. Click **BACK TO RESULTS**.
12. Check the result screen comes back, with the standings still right.
13. Click **View board** and **BACK TO RESULTS** twice more.
14. Check nothing breaks or goes blank.

### A8l. Trading closes when you are ready — ✅ passed 2026-11-17

Needs two players, so run it as part of Test B or with two windows on one
machine (`--host` and `--join`). Run and passed on the day the rule was built;
re-run it if anything touches readiness or the board's controls.

1. Start a two-player game and advance to year 1.
2. As player one, buy some shares of anything.
3. Press **Ready for New Year**.
4. Check the button now reads **Waiting...**.
5. Check every **BUY** button on the board is grayed out.
6. Check every **SELL** and **SELL ALL** button under Your Stalks is grayed out.
7. Press the button again to un-ready.
8. Check the buy and sell buttons come back.
9. Press ready again, then have player two stay unready for a moment.
10. Check player one still cannot trade while waiting.
11. Have player two ready up and check the year advances normally.

**What this is for:** the year ends the moment the last player readies, so
without this a player who has finished could sell everything by accident a
heartbeat before the prices move. See decisions.md D97.

**Also worth trying:** ready up, then un-ready, then trade, then ready again.
The board should follow each press with no leftover graying.

### A8m. A long special event reads in full

Three of the ninety event descriptions are longer than the three lines the top
bar reserves. They scroll rather than being cut off. See decisions.md D100.

1. Play years until an event description fills all three lines.
2. Check the text is not cut off mid-sentence with nothing to be done about it.
3. Move the mouse over the description and leave it there.
4. Check it pauses, then creeps down a line at a time.
5. Check it reaches the last line, pauses, and returns to the top.
6. Move the mouse away.
7. Check it goes back to the first line and stops.
8. Move the mouse over it and click once.
9. Check it keeps scrolling with the mouse moved away.
10. Click it again.
11. Check it stops and returns to the first line.
12. Hover a short description that fits in one or two lines.
13. Check it does not move at all.

**Also worth trying:** hover a long one, then end the year. The new year's
description should start at its first line rather than wherever the last one
had scrolled to.

### A8n. The year's news panel

1. Start a game and ready up to reach year 1.
2. Check a panel appears in the middle headed **Breaking Market News!**
3. Check it shows the event's description in full, not cut off.
4. Check it names the stalk and what happened to it underneath.
5. Check the board behind it is dimmed.
6. Try to click a BUY button behind the panel.
7. Check nothing happens — the panel is in the way on purpose.
8. Click **Close**.
9. Check the panel goes and the board is live again.
10. Ready up for the next year.
11. Check the panel comes back for the new year.
12. Close it by clicking anywhere on the dimmed area rather than the button.
13. Check that closes it too.
14. Ready up again and close the next one by pressing Escape.

**The no-event case is not reachable by playing normally.** There is an event
every year unless all nine targetable stalks are bankrupt at once, which is a
wipeout rather than a lull. It is covered by
`test_a_quiet_year_still_gets_a_panel_and_says_so` instead; do not go hunting
for it by hand.

17. Tick **Don't show again** and close the panel.
18. Ready up for the next year and check no panel appears.
19. Open **Settings** and check **Show the year's news pop-up** is unticked.
20. Tick it, leave Settings, and ready up again.
21. Check the panel is back.
22. Play until a year whose description is cut short in the top strip.
23. Check **... MORE** appears at the end of the strip.
24. Press it and check the panel comes back with the whole description.
25. Close the panel, then hover the strip instead.
26. Check it scrolls in place without reopening anything.

**What this is for:** the event is the one thing each year that moves the
market under you, and in the top strip alone it was easy to miss entirely. See
decisions.md D101, and D102 for the tick box and MORE.

### A8o. A company's details, and who is in it

Needs two players for the Investors list to be worth looking at.

1. Start a two-player game and reach year 1.
2. Click a stalk's row, on the name or the empty space - not the BUY button.
3. Check a panel opens with the company's name at the top.
4. Check there is a paragraph under it. It is placeholder text for now.
5. Check there is an **Investors** heading.
6. Check it says nobody owns any yet.
7. Close the panel and buy some shares of that company.
8. Open it again and check your own name is listed.
9. Have the other player buy some of the same company.
10. Open it again and check both names are listed.
11. Check neither name has a number beside it.
12. Sell your whole position and open it again.
13. Check your name has gone from the list.
14. Click the BUY button on a row rather than the row itself.
15. Check that buys shares and does **not** open the panel.

16. Open **BERRY BONDS FROM DIE HARD**, whether or not anybody holds it.
17. Check its Investors section says **Anonymous.** and names nobody.
18. Buy some BERRY BONDS and open it again.
19. Check it still says **Anonymous.** and does not name you either.

**What this is for:** seeing who is in what makes the board a place where
players watch each other. How much they hold is deliberately not shown - see
decisions.md D103.

### A9. Disconnection

| Step | Expected |
|---|---|
| Mid-match, close the guest's window entirely | Host's rankings drop to one player, and a message names who left. |
| Host readies up | **The year still advances.** |
| Start again, and this time close the **host's** window | Guest lands on the title screen, told the host closed the game. |

### A9a. Failures say what went wrong

One machine. No Steam, no second player needed.

1. Host locally on the default port.
2. Launch a second copy of the game and host locally on the **same** port.
   - "Could not listen on port NNNNN: something else may already be using it."
3. Change the port on the second copy and host again.
   - It hosts.
4. **JOIN GAME**, clear the address field, type `nope`, **JOIN LOCALLY**.
   - "Could not find nope. Check the address for a typo."
   - You stay on the title screen. Nothing is swapped.
5. **JOIN GAME**, type a real address with nothing listening on it (`127.0.0.1`
   on a port nobody is hosting), **JOIN LOCALLY**.
   - The lobby appears, saying it is connecting.
   - After about twelve seconds you are returned to the title screen with
     "Could not reach the host. They may have left."

**Failure signs:** any message ending in a number in brackets, like "(24)".

**Why step 5 is not an error message about the address.** ENet is UDP, so a
valid address with nothing on it cannot refuse the connection — opening the
socket succeeds and there is nothing to report yet. The failure can only be a
timeout, which is why it takes a few seconds and why the wording is about the
host rather than the address. Step 4 is the only client-side failure that knows
anything at the moment it happens. See decisions.md D74.

### A9 continued

**Failure signs:** the host stuck unable to advance — that was the deadlock
behind D46/D47 and is the single most important thing in this test. On the
other side, a guest left sitting on a board that answers every click with "Not
connected" instead of being told what happened; that was the state before D61.

**What still does not happen:** there is no rejoin. A player who drops is out
for the rest of that match, and if the host drops the match is over for
everybody. That is a known gap, not a fault — see porting-plan.md.

---

<a id="section-b"></a>

## Test B — two Steam accounts

**What this tests:** only that Steam's relay carries traffic between two
different users, and that lobbies are findable. Everything else was already
proven in Test A and does not change with the transport.

**Prerequisites that are easy to get wrong:**

- Steam running and signed in on both machines, with **different** accounts.
- The second account must **own the game or be in the app's developer group**
  in the Steamworks partner site. Steam refuses to initialize otherwise, and
  that is the likeliest first failure.
- **No `steam_appid.txt` is needed**, on either machine, whether the build is
  launched through Steam or by double-clicking it. The game passes its App ID
  to Steam itself. An earlier version of this list asked for one; that was
  wrong and was corrected on 2026-11-16 after a release build was run on a
  second machine without it.

### B1. Steam starts at all

| Step | Expected |
|---|---|
| **JOIN GAME** → **BROWSE ONLINE GAMES** | The list says "Signed in as <your persona name>". |

**Failure signs:** a message saying Steam is not running, or not installed.
If Steam *is* running, suspect the account ownership above.

### B2. Finding each other

| Step | Expected |
|---|---|
| Machine 1: **CREATE GAME** → **HOST ONLINE** | Lobby screen. Subtitle mentions invites, not a port. |
| Machine 2: **JOIN GAME** → **BROWSE ONLINE GAMES**, then **REFRESH** | Machine 1's game appears in the list, under the name they gave it. |
| Both: look at the lobby heading | The game's name, the same on both machines — not "LOBBY" or "JOINED". |
| Both: look at the player list | Steam names, not "Player". Type something in **Your name** first and check it is ignored for an online game. |
| Machine 2: **JOIN** on that row | Both reach the lobby, as in A1. |

**Failure signs:** the lobby never appearing in the list. Both accounts must be
running the same App ID, and the lobby is filtered on a `game=stalks` tag.

### B3. The settings reach an online game

The bug from the first Steam game: a match hosted through Steam always had
loans off, whatever the title screen said. The settings now sit on the same
panel as the button that starts the game, so there is nothing to carry.

| Step | Expected |
|---|---|
| **CREATE GAME**, set Years to 25, tick **Loans** | — |
| **HOST ONLINE**, then **Start** in the lobby | The board reads **Year: 0/25** and the **LOANS** button is there. |
| Leave, untick **Loans**, **HOST ONLINE**, **Start** | No **LOANS** button. |

You do not need the second account for this — a host can start alone.

**Failure signs:** the match not matching what you ticked. See decisions.md
D65.

**There are no settings on the online games list**, deliberately. It is for
finding a game to join; a joiner is told the settings by the host.

### B3b. The host leaving ends the game

Steam has no way to destroy a lobby — one lives until its last member leaves
— so the host shuts theirs on the way out and tells everyone. See
decisions.md D68.

| Step | Expected |
|---|---|
| Both in a lobby. Machine 1 (host) presses **LEAVE** | Machine 2 lands on the title screen, told the host left. |
| Machine 2: **BROWSE ONLINE GAMES**, **REFRESH** | The game is gone from the list. |
| Repeat, but have the host **close the window** instead of pressing LEAVE | Same outcome on machine 2. |
| Host starts a match, then machine 2 browses | The started game is not listed. |

**Failure signs:** machine 2 sitting on the lobby with a Ready button that
does nothing — the fault this was written for. A game still listed after it
started or after its host left.

### B3c. Invites

**Needs the Steam beta build.** Steam's invites only reach a game Steam installed, so a local export cannot run this section.

Phase 6 is not done until two accounts can meet this way as well as through
the browser. See decisions.md D69.

| Step | Expected |
|---|---|
| Machine 1: host online, then press **INVITE** in the lobby | Steam's own friend picker opens. |
| Host **locally** instead | No INVITE button. |
| Invite the second account | The invitation arrives. |
| Machine 1: tick **Invite only** on Create Game, host, and have machine 2 **REFRESH** the online list | The game is not listed. |

**Failure signs:** no INVITE button on an online game, or one on a local game;
the picker not opening; an invite-only game appearing in the list.

> **Since run:** the port went up as a beta branch on 2026-11-20, and invites
> worked between two real installs of it (see "Known gaps" at the end). The
> note below is why that had to wait.
>
> **Accepting an invite cannot be tested before the port is uploaded.** Steam
> launches whatever is installed for App ID 1821800, which is the published
> Unity original, so following an invitation starts the old game no matter
> what is running locally. The same goes for a cold start through
> `+connect_lobby`. Both are written and both wait on a Steam branch upload.
> See decisions.md D57.

### B4. Playing

Repeat **A3 through A7** over the Steam connection. They are the same screens
and the same code; what is being checked is that the traffic arrives.

**Failure signs:** anything that worked in Test A failing here points at the
Steam transport specifically, which is a much narrower place to look.

### B5. Avatars and the supporter message

**Steps 1-3 and 10-11 passed on 2026-11-16.** The portraits are pixelated and
that is expected: Steam's smallest portrait is 32 pixels square and a lobby row
is sixteen tall on the game's grid. Left as it is on purpose.

With two Steam accounts, in a lobby:

1. Host a game from one account and join from the other.
2. Check each player row shows that account's Steam portrait.
3. Check your own row shows your portrait too, not only the other player's.
4. Have the other player press Ready.
5. Check the portraits stay put - the list is rebuilt whenever anything
   changes, so this is where they would vanish.
6. Have them leave and rejoin.
7. Check their portrait comes back.
8. Start a single-player game instead.
9. Check the lobby shows no portraits and no blank squares where they would
   be.

On the title screen:

10. Sign in as an account that owns the supporter DLC.
11. Check **Thanks for Supporting the Devs!** appears under the tagline.
12. Sign in as an account that does not own it.
13. Check the message is absent.
14. Close Steam entirely and start the game.
15. Check the message is absent rather than shown by default.

### A9 - The host leaves and somebody else takes over

**Needs two Steam accounts on two machines.** None of this is covered by the
suite: the decision about who takes over is tested (`test_lobby_migration.gd`)
and so is continuing a match from a client's copy
(`test_host_migration.gd`), but nothing that talks to Steam is. See
decisions.md D104 and D105.

Expect each handover to take a few seconds, and up to twenty before it gives
up. The screen freezes during the wait with a notice over it (D337):
"Migrating to new host..." at first, then "<name> will now host.
Migrating..." once Steam has picked. The notice goes when the match resumes.

In a lobby, before the match has started:

1. Host a Steam game on machine A.
2. Join it from machine B.
3. Quit the game entirely on machine A.
4. Check machine B ends up in a lobby rather than on the title screen.
5. Check machine B is now the host - it has the Start button.
6. Check the lobby still shows the same game name.
7. Start the game on machine A and open Join Game.
8. Check the migrated lobby is listed. **This is the step that failed first
   time** - the leaving host used to shut the lobby down on its way out
   (D106).
9. Check the listed row shows the right name, year limit and starting cash.
10. Join it from machine A.
11. Check A appears in B's lobby as a new player.
12. Press Start on B.
13. Check both machines reach the playing screen.

In a match already under way:

14. Host a Steam game on machine A, join from B, and start the match.
15. On each machine, buy a different stalk, so each player has a position.
16. Note B's cash, B's holdings, the year, and two or three prices.
17. Quit the game entirely on machine A.
18. Check machine B stays on the playing screen, with "Migrating to new
    host..." or "<B's name> will now host. Migrating..." over it, and that the
    notice goes once B is hosting (D337).
19. Check the year is unchanged.
20. Check the prices are unchanged.
21. Check B's own cash and holdings are unchanged.
22. Check A still appears on the board, with the net worth they had.
23. Check B can buy and sell.
24. Ready up on B and check the year advances with only B playing.
25. On machine A, open Join Game.
26. Check the match is **not** listed - a game under way is unlisted on
    purpose, and is reached by invite instead (D106).

Coming back after the handover:

27. Start the game on machine A.
27a. Check **REJOIN GAME** is showing on the title screen.
27b. On A, press **REJOIN GAME**.
28. Check A lands on the playing screen rather than in a lobby.
29. Check A's cash is the figure it had before A quit.
30. Check A's holdings are the ones A had before quitting.
31. Check A is not already readied for the year.
32. Check the board on B shows A back in the standings.
33. Check the rankings order has A and B in their original places.

Somebody else arriving mid-match, who was never in it:

34. From a third account not in the match, try to join that lobby.
35. Check they are turned away with a reason rather than seated.
36. Check the match on A and B is undisturbed.

With three machines, if available:

37. Host on A, join from B and C, start the match.
38. Quit on A.
39. Check B and C both end up in the same match, with one of them hosting.
    The one that did not become host should show "<new host's name> will now
    host. Migrating..." before the board comes back (D337).
40. Check the one that did not become host can still buy and sell.

### B6 - Rejoining a match you dropped out of

**B6a-B6h passed on 2026-11-18** and **B6i on 2026-11-19**, on a Steam build
with two accounts on two machines. The one fault that came back from the first
run was that the title screen went on offering a game that had ended; B6i covers
the fix for it (D115).

**Also confirmed on 2026-11-19, unprompted by any of the steps below** - worth
keeping because it is the whole feature end to end, through a migration:

1. A hosts, B joins, both reach the board.
2. B quits to desktop, restarts the game, sees **REJOIN GAME**, and rejoins successfully.
3. A quits to desktop. B takes the match over as host (A9).
4. A restarts the game, sees **REJOIN GAME**, and rejoins the match **now hosted by B**.

Step 4 is the one that could only work if the lobby owner is read at rejoin
time rather than remembered (D111), and it did.

**Needs two Steam accounts on two machines.** None of the Steam plumbing is
covered by the suite. What *is* covered is the economics of being away
(`test_away_players.gd`), the host's refusals (`test_host_migration.gd`) and
every decision `Main` makes (`test_main_rejoin.gd`), so a failure here is
almost certainly Steam's answer rather than the game's logic. See decisions.md
D110 and D111.

Call the machines **A** and **B** throughout. A hosts.

#### B6a. The button only appears when there is something to rejoin

1. On B, delete `%APPDATA%\Godot\app_userdata\Stalks Stalks Stalks\last_match.cfg` if it exists.
2. Start the game on B.
3. Check the bottom row of the title screen shows **QUIT TO DESKTOP** on the left and nothing on the right.
4. On A, host an online game.
5. On B, join it from the lobby list.
6. On B, press Ready.
7. On A, press Start.
8. Check both machines are on the playing screen.
9. On B, press Escape, then **Leave Game**, then confirm.
10. Check B is on the title screen.
11. Check **REJOIN GAME** is now at the right-hand end of the bottom row, level with QUIT TO DESKTOP.

#### B6b. Going back in, as a client

12. On B, press **REJOIN GAME**.
13. Check B shows **Rejoining <the game's name>...** under the panel while it works.
14. Check B lands on the **playing screen**, not on a lobby.
15. Check B is on the same year as A.
16. Check B's cash matches what A's rankings show for B.
17. Check B's owned-stalks list shows the holdings B had before leaving.
18. On B, buy one share of any stalk.
19. Check A's rankings show B's net worth change.

#### B6c. The match goes on without you

20. On A, note B's net worth from the rankings.
21. On B, press Escape, then **Leave Game**, then confirm.
22. On A, check B's row is still in the rankings, tagged **(away)**.
23. On A, check B's ready dot is gray rather than red.
24. On A, check the waiting line does not name B.
25. On A, press Ready.
26. Check the year advances **without waiting for B**.
27. On A, check B's net worth has changed - they were paid their dividends.
28. On A, advance two more years the same way.
29. On B, press **REJOIN GAME**.
30. Check B lands on the current year, not the year they left.
31. Check B's cash and holdings reflect the three years that passed.

#### B6d. A loan goes unpaid while you are away

Loans must be enabled, and B must be past year 2.

32. On B, take a loan.
33. Note the balance and the minimum payment shown on B.
34. On B, press Escape, then **Leave Game**, then confirm.
35. On A, advance one year.
36. On B, press **REJOIN GAME**.
37. Check B's loan balance has grown by roughly 10% plus a year's interest.
38. Check B's loan panel shows one missed payment.
39. On B, press Escape, then **Leave Game**, then confirm.
40. On A, advance one year.
41. On B, press **REJOIN GAME**.
42. Check the balance has grown again, by roughly 15% plus interest, and shows two missed payments.
43. On B, press Escape, then **Leave Game**, then confirm.
44. On A, advance one year.
45. On B, press **REJOIN GAME**.
46. Check B is **bankrupt**: no cash, no holdings, and BANKRUPT in the rankings on both machines.

#### B6e. Rejoining a match that changed hands

47. Start a fresh online game with A hosting and B joining, and reach the playing screen.
48. On B, press Escape, then **Leave Game**, then confirm.
49. On A, press Escape, then **Leave Game**, then confirm.
50. On B, press **REJOIN GAME**.
51. Check B fails with a sentence on the title screen rather than hanging.

A third account would be needed to test rejoining a match that migrated and is
still running; with two, step 49 ends the match, which is what step 51 checks.

#### B6f. Failing cleanly

52. On B, with REJOIN GAME showing, close the game on A entirely.
53. On B, press **REJOIN GAME**.
54. Check B stays on the title screen with a sentence saying the game is gone.
55. Check **REJOIN GAME** is still there - a failed attempt does not forget the match.
56. On B, open the **JOIN GAME** tab and pick a game that is no longer there (host one on A, start it, then press Join on B).
57. Check B reports a reason rather than appearing to do nothing. This is the fault D112 fixed, on the path REJOIN GAME shares.

#### B6g. A finished match is not offered

58. Play a short online match (set the year limit to 1 or 2) through to the result screen on both machines.
59. On B, go back to the title screen from the result screen.
60. Check **REJOIN GAME** is absent.

#### B6h. The host rejoining

61. Start an online game with A hosting and B joining, and reach the playing screen.
62. On A, press Escape, then **Leave Game**, then confirm.
63. Wait for B to take the match over - B should end up on the playing screen as the host (see A9).
64. On A, check **REJOIN GAME** is showing.
65. On A, press it.
66. Check A lands on the playing screen as a **client** of B, with A's own cash and holdings.
67. On B, check A's row loses its **(away)** tag.
68. Check the **(Host)** tag is on B on both machines.

#### B6i. The button is only there when the game is — ✅ passed 2026-11-19

**Added after the first Steam run, 2026-11-18.** Everything else in B6 passed;
this did not exist, and the title screen went on offering a game that had
ended. Steam is now asked before the button appears, and again every five
seconds while the title screen is up (D115). These steps are the ones that
check it, and they are worth running first: the rest of B6 assumes the button
means something.

Machine **B** does all of this unless a step says otherwise.

The case that was reported — a game you were the last one in:

1. Host an online game on B and do not let anybody join it.
2. Press Start and reach the playing screen.
3. Press Escape, then **Leave Game**, then confirm.
4. Check **REJOIN GAME** is **not** on the title screen.
5. Start a single-player game.
6. Leave it back to the title screen.
7. Check **REJOIN GAME** is still absent.

A game that is still being played:

8. On A, host an online game; join it from B and reach the playing screen.
9. On B, press Escape, then **Leave Game**, then confirm.
10. Check **REJOIN GAME** appears, within a second or two of the title screen.
11. Start a single-player game on B.
12. Leave it back to the title screen.
13. Check **REJOIN GAME** is still there - the match on A is still running, and a solo game in between changes nothing.

The button going away on its own:

14. With B sitting on the title screen and REJOIN GAME showing, finish the match on A - play it out to the result screen.
15. Watch B's title screen without touching it.
16. Check **REJOIN GAME** disappears within about five seconds.
17. Check it does not come back.

The same, for a host who closes the game rather than finishing it:

18. On A, host an online game; join from B and reach the playing screen.
19. On B, press Escape, then **Leave Game**, then confirm.
20. Check **REJOIN GAME** is showing on B.
21. On A, close the game entirely.
22. Watch B's title screen.
23. Check **REJOIN GAME** disappears within about five seconds.

Steam closed, and a connection that drops:

**Closing Steam while the game is running is not a test you can do.** Steam
closes the game with it, because the game was launched through Steam. The steps
that used to be here asked for exactly that and were replaced on 2026-11-19
after the owner met it. **The replacements passed the same day**, and the run
went further than the steps ask: A exited Steam, which closed A's game; the
match migrated to B; A reopened the game with Steam closed and saw no button;
A then started Steam, relaunched, saw the button, and rejoined the match now
hosted by B.

24. Close Steam entirely.
25. Launch the build by double-clicking it, rather than through Steam. (No `steam_appid.txt` is needed - see the prerequisites at the top of Test B.)
26. Check **REJOIN GAME** is absent, and that the title screen is otherwise normal.
27. Start Steam, wait for it to sign in, then start the game again.
28. Check **REJOIN GAME** is back, and that pressing it still works.

A host that loses its connection rather than leaving — run on 2026-11-19 and
**passed**:

29. On A, host an online game; join from B and reach the playing screen.
30. On B, press Escape, then **Leave Game**, then confirm.
31. Check **REJOIN GAME** is showing on B.
32. Disconnect A from the internet, leaving the game running.
33. Wait a minute, watching B's title screen.
34. Check **REJOIN GAME** is **still showing** on B.
35. Reconnect A to the internet.
36. Check **REJOIN GAME** disappears from B.

**Step 34 is the deliberate part, not a bug.** A host that has gone quiet for a
minute may be back in the next one, and D115's rule is that only a definite "that
game is not there" forgets the record - a silence never does. The cost is that B
could press the button during the outage and be told it could not reach the host
(the twelve-second join timeout, D67). The alternative is a player losing their
seat because their friend's router blinked, which is worse.

**Step 36 is right, and the mechanism is Steam's rather than the game's.** The
lobby had one member left in it, and that member's membership did not survive
the outage, so by the time Steam's view settled there was no lobby - which is
what B's next query found. The game did nothing special here; it asked the same
question it asks every five seconds and acted on a different answer. The exact
Steam-side sequence was not established and is not relied on: the game treats
"the lobby is gone" the same whatever made it go.

#### B6j. Coming back through Steam's friends list — **run on 2026-11-20**

**Needs the Steam beta build.** A local export cannot run this section; coming back in a local test is REJOIN GAME, covered in B6 and B6i.

**Needs a build Steam installed**, not one copied onto the machine, because
Steam's friends list only offers "Join Game" for a game it owns the
installation of. That became possible when the game went up as a beta branch,
and it was run then: **Join Game works for an ordinary online game, and is not
offered for an invite-only one.**

The second half of that is the correct answer rather than a gap. An invite-only
game is created as `k_ELobbyTypePrivate` (`steam_service.gd`), which Steam does
not show to friends at all - that is the whole difference between it and a
public lobby, and it is what the setting promises. The lobby type that *would*
put a game in the friends list without listing it in the browser is
`k_ELobbyTypeFriendsOnly`, which this game does not use and which would not be
invite-only any more. So there is nothing to fix here; an invite is how you get
into an invite-only game.

1. On A, host an online game; join from B and reach the playing screen.
2. On B, quit to desktop entirely.
3. On A, keep playing - advance a year or two.
4. On B, open Steam's friends list and find A.
5. Check Steam offers **Join Game** on A.
6. Click it.
7. Check B's game launches, or comes to the front if it is running.
8. Check B lands on the **playing screen**, on the same year as A, with B's own cash and holdings.
9. On A, check B's row loses its **(away)** tag.

**Step 8 is the one that was broken.** Until D116 the host welcomed a returning
peer back onto its seat and never told it the match had begun, so B was left on
a lobby screen while the game ran on - with a Ready button that reached the
year gate. REJOIN GAME was unaffected and is not a test of this.

**If step 5 shows nothing**, that is Steam's decision, not the game's. Two
things to check before suspecting the port: whether the lobby was created
**invite only**, which makes it `k_ELobbyTypePrivate` and is not offered to
friends at all - confirmed in play, see above - and whether both accounts
actually see each other as friends.
The lobby being absent from the in-game browser is expected and is not the
cause - a match in progress is deliberately unlisted but still joinable (D106).

#### What a failure in B6i means

- **The button never appears, even for a match that is definitely running** -
  Steam is not answering `requestLobbyData` for a lobby this machine is not in,
  or the answer is arriving with `success` 0. The game log is the place to look.
- **The button appears and then vanishes every few seconds** - the answer is
  arriving inconsistently. Nothing in the game decides this on a timer other
  than the five-second re-ask.
- **The button survives a finished match** (steps 15-17) - the host did not
  write `state = over`, or it is not being read back. Only the lobby's owner
  can write it, so check which machine hosted.
- **The button survives a lobby everybody left** (steps 3-4) - this one does
  not depend on Steam at all: leaving a lobby you were the last member of
  forgets the record on the spot. A failure here is in the game, not in Steam.

#### What a failure here means

- **"That game no longer exists." when the match is still running** - Steam is
  refusing a client into an unlisted lobby. That is the one assumption the code
  could not verify (D111); it would mean `hide_lobby_from_the_browser` has to
  do something other than write metadata.
- **B sits on "Rejoining..." and then reports it could not reach the host** -
  the 12-second join timeout (D67). The lobby was reachable and the host was
  not.
- **"That game has already started."** - the host did not recognize B's Steam
  ID on the roster. A different Steam account from the one that was playing, or
  a match the roster was rebuilt on.
- **B lands on a lobby instead of the board** - `_on_rejoin_landed` was not
  reached; the welcome arrived down the ordinary join path.

#### B6k. The host checks each account with Steam — **passed 2026-12-20** after D449

Not yet run. Two Steam accounts, A and B (decisions.md D447, D448). The host now
asks Steam who has connected, so a fault here would turn a real player away. Every
connection also goes through Steam's relay now (D448), so step 2 failing to
connect points there.

**First run, 2026-12-20:** steps 1 to 9 passed; at steps 10 and 11 B went to
the title screen instead of taking over. Fixed by D449. Run it again with a
build exported after D449, and if a step fails, send B's log (development.md
§10): its `[migration]` lines show which message arrived first.

**Second run, 2026-12-20, with a build exported after D449: passed.** Two
accounts on two machines. The host quitting handed the match to B both with and
without B having quit and rejoined first, and every player came back with their
own cash and holdings.

1. On A, host an online game.
2. On B, join it.
3. Check B is in the lobby on both machines, with B's own Steam picture.
4. On A, start the match and buy something on both machines.
5. Play one year.
6. On B, quit to desktop.
7. On B, start the game.
8. On B, press **REJOIN GAME**.
9. Check B has its own cash and holdings.
10. On A, quit to desktop.
11. Check B takes over the match.
12. On A, start the game.
13. On A, press **REJOIN GAME**.
14. Check A has its own cash and holdings.

If step 8 or 13 says "That game has already started.", Steam did not recognize the
returning account. Look at `SteamTransport.account_of`.

### B7 - The host leaves while you are reading the result

**B7a, B7c and B7d passed on 2026-11-20** with two accounts on two machines.
B7b and B7e have not been run. Covers D122 and D123. Call the machines **A** and
**B**; A hosts.

The suite covers every decision `Main` makes here without Steam
(`test_main_migration.gd`), so a failure in these steps is more likely to be
Steam's answer about who owns the lobby than the game's logic.

#### B7a. You stay on the standings

1. On A, host an online game and set the match to 2 years.
2. On B, join it from the lobby list.
3. On B, press Ready.
4. On A, press Start.
5. Play both years out on both machines, readying up each year.
6. Check both machines show the result screen with the final standings.
7. Note the seed printed at the bottom of B's result screen.
8. On A, press **MAIN MENU**.
9. Check A is on the title screen.
10. Check B is **still on the result screen**, with the same standings and the
    same seed as step 7.
11. Check B is **not** in a lobby, and that no Play button is on screen.

#### B7b. There is no rematch button to press

12. On B, check the result screen shows **VIEW BOARD** and **MAIN MENU** only,
    with no PLAY AGAIN.
13. On B, press **VIEW BOARD**.
14. Check the board shows the final prices and **BACK TO RESULTS** in the
    bottom bar.
15. On B, press **BACK TO RESULTS**.

#### B7c. The finished game is not offered again

16. On B, press **MAIN MENU**.
17. Check B is on the title screen and **REJOIN GAME** is not shown.
18. On A, open the lobby list.
19. Check the finished game is not in it.

#### B7d. A question does not outlive its screen

20. On A, host an online game; on B, join, ready up, and let A start it.
21. On B, press Escape, then **Leave Game**, and leave the confirmation open.
22. On A, press Escape, then **Leave Game**, and confirm.
23. On B, check the confirmation has gone and B is reading the board or the
    standings, not a question about a game that has ended.

#### B7e. Play again still works on its own

24. On B, start a single-player game of 2 years from the title screen.
25. Play it out to the result screen.
26. Check **PLAY AGAIN** is on the result screen.
27. On B, press **PLAY AGAIN**.
28. Check a new match starts at Year 0.
29. Play it out and check the seed differs from the one in step 25.

**If something goes wrong here**

- **B lands in a lobby named after the finished game** - the fault D122 fixed.
  `_migrating_in_match` is false on the result screen again, or
  `_show_the_screen_for` is not being reached.
- **B lands on the board with a disabled "Game Over" button** - the three-way
  is picking case 2 over case 1; `state.is_over` is not arriving in the
  snapshot.
- **B is dropped to the title screen** - with two accounts B becomes the host,
  so this means `take_over` failed rather than that B was refused. The log's
  `[migration]` lines say which.
- **A third player is refused with "That game has finished."** - `why_not_rejoin`
  is checking `is_over` before the seat again (D122).

### B8 - A rematch

**Passed on 2026-11-20** with two accounts on two machines, along with four
cases these steps do not ask for — they are B8g below, because every one of them
is a rematch meeting host migration and that is where the last four faults came
from. Covers D124. Two Steam accounts on two machines, **A** and **B**; A hosts.

One thing came back from that run and is fixed: a client was told the host
wanted another game only by a button quietly changing its label. There is a line
on the result screen now, the same one the host sees naming who asked (B8a step
10a).

**Button wording is the owner's.** The steps name them by what they do.

`test_rematch.gd` drives all of this over a real socket, so a failure in these
steps is more likely to be Steam than the game's logic. What the suite cannot
reach is a third player, so the one case left to judgment is a rematch where
one of three declines.

#### B8a. The client asks, the host offers

1. On A, host an online game and set the match to 2 years.
2. On B, join it, press Ready, and let A press Start.
3. Play both years out on both machines.
4. Check both machines show the result screen.
5. On B, press the request-rematch button.
6. Check B's button now says the request has been made and cannot be pressed again.
7. Check A's result screen names B as having asked.
8. On A, press the return-to-lobby button.
9. Check A shows the lobby, headed with the same game name.

#### B8b. The client takes a seat

10. Check B is still on the result screen, and its button now offers a way into the lobby.
10a. Check B's result screen says in words that the host has gone back to the lobby.
10b. On B, press **VIEW BOARD** and check the bottom bar says it too, alongside the game being over.
10c. On B, press **BACK TO RESULTS**.
10d. On B, switch between **FINAL STANDINGS** and **YEAR BY YEAR** and check the panel does not change size (D125).
10e. On A, check the lobby panel is the same size with two players in it as it was with one.
10f. On A, press **LEAVE**, and check the lobby panel's heading started level with STALKS STALKS STALKS and its bottom edge level with QUIT TO DESKTOP.
11. On B, press it.
12. Check B shows the lobby.
13. Check A's lobby lists both players.
14. On B, press Ready.
15. On A, press Play.
16. Check both machines show Year 0 of a new match.
17. Check both players have the starting cash and no holdings.
18. On B, buy one share of any company and check it appears on both machines.

#### B8c. It is a different market

19. Play the new match out to the result screen on both machines.
20. Check the seed on the result screen differs from the one in step 4.

#### B8d. Declining leaves you alone

21. On A, press the return-to-lobby button.
22. On B, do not press anything.
23. Check A's lobby lists only A.
24. On A, press Play.
25. Check A is on Year 0 of a new match.
26. Check B is **still on the result screen** of the finished match.
27. Check B's rematch button no longer offers a way in.
28. On B, press **MAIN MENU** and check B reaches the title screen.

#### B8e. A rematch of a rematch

29. On A, host an online game of 2 years; on B, join, ready, and let A start it.
30. Play it out on both machines.
31. On A, press return-to-lobby; on B, join; on A, press Play.
32. Play that match out on both machines.
33. On A, press return-to-lobby; on B, join; on A, press Play.
34. Check both machines reach Year 0 again, with the starting cash and no holdings.
35. Check the year-by-year tab shows only the current match's years.

#### B8f. The host leaves mid-offer

36. On A, host an online game of 2 years; on B, join, ready, and let A start it.
37. Play it out on both machines.
38. On A, press the return-to-lobby button.
39. On A, press **LEAVE** in the lobby.
40. Check B is still on the result screen and has not been dropped to the title screen.

#### B8g. A rematch meeting host migration — **passed 2026-11-20**

Four cases found by playing rather than by these steps. They are the ones worth
re-running after any change to migration or to the rematch, because each is a
rematch lobby changing hands.

41. A returns to the lobby, B follows, then A leaves. Check the lobby migrates to
    B and B can carry on.
42. With A gone and B now hosting, check B's result screen offers the way back to
    the lobby, and that starting a new game from it works.
43. A returns to the lobby and B goes to the title screen instead. Check B can
    see that lobby in the browser and join it, and that the game then starts.
44. A goes to the title screen, so the match migrates to B. B returns to the
    lobby. Check A can see that lobby in the browser and join it.

**If something goes wrong here**

- **B's buttons do nothing after a rematch** - the peer maps were not rebuilt;
  `local_player_id()` reads `_player_by_peer[HOST_PEER_ID]` (D124).
- **B cannot rejoin after dropping out of a rematch** - the seats lost their
  Steam IDs when the roster was rebuilt. `test_rematch.gd` has a named test for
  this, so suspect the Steam ID arriving as 0 rather than the rebuild.
- **The rematch replays the same market** - the seed was not cleared, so
  `build_authority` kept the finished match's.
- **B is pulled into a match it declined** - the result screen is treating
  `match_started` as a reason to change screen rather than to close its own way
  in (D124).
- **The game is not in the browser during a rematch lobby** -
  `reopen_lobby_to_the_browser` was not called, so the lobby is still marked
  finished from `_on_match_finished`.

<a id="section-c"></a>

### C - Choosing StalkleHeads (phase S5) — **passed 2026-11-22**

**Run on 2026-11-22**, C1-C5, two Steam accounts on two machines for C3-C5. Every
check passed. Three things came back, none of them a failure of S5:

- **C1 step 9:** the panel is the same size on both tabs, but the second column
  starts further left on HOST ONLINE than on SINGLE PLAYER, because the label column
  was as wide as its widest visible label. Fixed afterwards: both tabs now line the
  settings up at the same place (D173).
- **C2 step 3:** the twenty-row board scrolls, but nothing said so except a row cut
  off at the bottom. Fixed afterwards with a thin scroll bar (D173).
- **C2 step 5:** Teamsters went from 150 to 207 without splitting. Correct: in
  StalkleHeads a stalk splits above 300, not 150 (design §3.6).
- **C5 step 6:** B showed "A StalkleHeads match cannot change hosts yet." and was
  back at the title screen.

Built on 2026-11-22 (decisions.md D171). The suite covers the choice itself, the
board it builds, players' trades reaching flow, the snapshot, the lobby row's text
and the title card's size, all without Steam. What it cannot reach is two Steam
accounts reading a real lobby, and whether the row reads well.

**StalkleHeads is not playable on screen yet.** The playing screen is the base
game's, showing the twenty-row board with nothing about earnings. That is S7. These
steps check only that the mode is chosen, travels and is shown; do not judge the
game itself from them.

**The mode names are the games' own**: *Stalks Stalks Stalks* and *StalkleHeads*.
They are in one place, `GameMode.label` in `src/data/game_mode.gd`, if they should
read differently.

#### C1. The title screen, one machine, no Steam needed

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Check there is a **Game** row, and it reads **Stalks Stalks Stalks**.
4. Click the **Game** list.
5. Check it offers **Stalks Stalks Stalks** and **StalkleHeads**, and nothing else.
6. Click **StalkleHeads**.
7. Click **HOST ONLINE**.
8. Check the **Game** row still reads **StalkleHeads**.
9. Check the panel is the same size as it was on **SINGLE PLAYER**.
10. Check every row fits inside the panel, with **HOST ONLINE** at the bottom right and nothing cut off.
11. Click **JOIN GAME**, then **SETTINGS**, then **SINGLE PLAYER**.
12. Check the panel did not change size on any of them.

#### C1a. Re-check after D173: the settings line up — **passed 2026-11-22**

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Check the fields (the boxes after **Your name**, **Game**, **Years** and the rest) start at the line where the **SINGLE PLAYER** and **HOST ONLINE** tabs meet.
4. Click **HOST ONLINE**.
5. Check the fields start at exactly the same place as on **SINGLE PLAYER**.
6. Check every label still fits to the left of its field, with nothing cut off.

#### C2. A StalkleHeads single-player match starts, one machine

1. On **SINGLE PLAYER**, set **Game** to **StalkleHeads**.
2. Click **START**.
3. Check the board has twenty rows, including companies the base game does not have (some are placeholders named like *Transportation Company A*).
4. Press Ready.
5. Check the year reads **1** and prices have moved.
6. Quit to the title screen.
7. Set **Game** to **Stalks Stalks Stalks** and click **START**.
8. Check the board is the usual ten stalks, all at 100.

#### C2a. Re-check after D173: a list that scrolls says so — **passed 2026-11-22**

1. On **SINGLE PLAYER**, set **Game** to **StalkleHeads** and click **START**.
2. Check there is a thin bar down the right-hand side of the stalk list, lighter than the panel behind it.
3. Scroll the list with the mouse wheel.
4. Check the bar's lighter part moves down as the list scrolls.
5. Check the column headings still sit above their columns.
6. Quit to the title screen, set **Game** to **Stalks Stalks Stalks**, and click **START**.
7. Check the ten-stalk board's headings still sit above their columns.

#### C2b. Re-check after D174: a list that fits has no bar — **passed 2026-11-22**

1. On **SINGLE PLAYER**, set **Game** to **Stalks Stalks Stalks** and click **START**.
2. Check the stalk list has no scroll bar.
3. Check the headings still sit above their columns.
4. Buy shares in one stalk.
5. Check the owned stalks list has no scroll bar.
6. Check the player rankings list has no scroll bar.
7. Quit to the title screen, set **Game** to **StalkleHeads**, and click **START**.
8. Check the stalk list shows its scroll bar.
9. Quit to the title screen and click **HOST ONLINE**, then host.
10. Check the lobby's players list has no scroll bar with one player in it.

#### C2c. Re-check after D175: the bottom bar and scrolling text — **passed 2026-11-22**

1. On **SINGLE PLAYER**, tick loans, set **Game** to **Stalks Stalks Stalks**, and click **START**.
2. Click **Ready for New Year**.
3. Check the message beside **LOANS** is level with **LOANS** and **Ready for New Year**.
4. Take a loan.
5. Check **PAY LOAN** has not moved, with **Min** under it.
6. Hover **My Pillow, Your Pillow, We're All Pillows!** on the board.
7. Check the end of the name holds for about two seconds before it goes back to the start.
8. Play on until an event description runs past two lines.
9. Hover the description.
10. Check it moves up one line at a time, about three seconds apart.
11. Check the last lines hold for about five seconds before it goes back to the top.
12. Check **... MORE** stays in one place and no word is hidden under it.
13. Check a long bottom-bar message runs up to **Ready for New Year** before it wraps.

#### C3. The lobby row says which game it is, two Steam accounts

Two accounts on two machines, **A** and **B**. A hosts.

1. On A, click **HOST ONLINE**.
2. Set **Game** to **StalkleHeads** and **Years** to 10.
3. Click **HOST ONLINE** at the bottom of the panel.
4. Check A shows the lobby.
5. On B, click **JOIN GAME**.
6. Find A's game in the list.
7. Check its second line starts with **StalkleHeads**, followed by **10 years**.
8. On A, leave the lobby.
9. On A, click **HOST ONLINE**, set **Game** to **Stalks Stalks Stalks**, and host again.
10. On B, refresh the list.
11. Check A's game's second line now starts with **Stalks Stalks Stalks**.
12. On A, leave the lobby.

#### C4. A client joins a StalkleHeads game, two Steam accounts

1. On A, host an online game with **Game** set to **StalkleHeads** and loans ticked.
2. On B, join it from **JOIN GAME**.
3. Check B reaches the lobby with no error.
4. On A, press **Start**.
5. Check both machines show the same twenty rows at the same prices.
6. On both machines, press Ready.
7. Check both machines show year 1 with the same prices.
8. On B, buy some shares of any company.
9. Check B's cash went down by the cost and B holds the shares.
10. Play to the end of the match.
11. Check both machines show the same final standings.

#### C5. What must refuse, two Steam accounts — **superseded by S6**

**Do not run this any more.** It passed on 2026-11-22, when a StalkleHeads match
could not change hosts. Since S6 (D176-D178) it can, so step 5 now gives the
opposite result: B carries on hosting. Section D below replaces it. Kept as the
record of what was run.

**A StalkleHeads match cannot change hosts yet** (D171): the market is not sent to
clients until S6, so a client has nothing to carry on from. This step checks it
fails cleanly rather than inventing a market.

1. On A, host a StalkleHeads game; on B, join it.
2. On A, press **Start**.
3. On both machines, press Ready once, to reach year 1.
4. On A, quit the game to the desktop.
5. Check B shows a message that the game could not continue, and returns to the title screen rather than freezing or showing a board.
6. Write down the message B shows.

#### What a failure here means

- **C1 step 9 or 10** is a layout fault: the card is a fixed size (D86, D125) and
  the Game row must fit inside it. Send a screenshot.
- **C3 step 7 showing no mode** means the lobby key did not publish; a screenshot
  of the row and the console output help.
- **C4 step 3 failing with "Unknown stalk"** means the client did not load the
  StalkleHeads companies when the host's settings arrived.
- **C5 step 5 freezing** rather than returning is a fault; the message's wording
  is not, and can change.

<a id="section-d"></a>

### D - A StalkleHeads match over the wire (phase S6) — **passed 2026-11-22**

**Run on 2026-11-22**, D1-D4, two Steam accounts on two machines, on a locally
exported build containing S6. Every check passed:

- **D1:** B rejoined with **REJOIN GAME** on A's year. Prices, yearly changes and
  B's cash matched, and so did bankruptcies after the next year.
- **D2:** A quit. B stayed on the playing screen on the same year with the same
  prices, and carried on: trades and year advances worked.
- **D3:** A came back with **REJOIN GAME** (step 31 originally said a Steam invite,
  which a locally exported build cannot accept; corrected below). A landed on B's
  year with matching prices.
- **D4:** The final standings and the YEAR BY YEAR page matched on both machines.
- **Also checked, unscripted:** a rematch after the match. The rematch request and
  the lobby notices worked, both players reached the lobby, and the new match
  started in StalkleHeads and played normally.

**The build must contain S6.** A build made before S6 is on `main` fails at step 23
with "A StalkleHeads match cannot change hosts yet." That is the old build, not a
fault. To check a checkout before exporting it: open `src/sim/match_setup.gd` and
search for `cannot change hosts yet`. If it is there, the checkout is older than S6.

**First attempt, 2026-11-22, on a build from before S6:** D1 steps 12-14 and 19
matched, and D2 step 23 gave the old refusal. Those D1 results do not count for S6:
before S6 a rejoin already copied the twenty board rows, which is all D1 can see.
Run D again on a build that contains S6.

**Needs two Steam accounts on two machines**, A and B, both on the same build.
Built on 2026-11-22 (decisions.md D176-D178). The suite proves, without Steam, that
a client's copy of the market is the host's to the bit after a snapshot, a year, a
rejoin and a host migration (`test_wire.gd`). What it cannot reach is Steam itself,
and two different computers doing the same arithmetic.

**What you can see is limited.** The playing screen is still the base game's (S7):
the twenty-row board, prices, cash, standings and the year-by-year page. Nothing
about earnings is on screen. So every check below compares those. If they match on
both machines, the market underneath matches too, because the prices are worked
out from it.

Before starting, on each machine:

1. Start the game.
2. Check the title screen's **Game** row can be set to **StalkleHeads**.

#### D1. Rejoining a StalkleHeads match

3. On A, set **Game** to **StalkleHeads**, then host an online game.
4. On B, join it from **JOIN GAME**.
5. On A, press **Start**.
6. On B, buy some shares of any company.
7. On both machines, press Ready.
8. Repeat step 7 until the year is 5.
9. On B, press Escape, then **Leave Game**, then confirm.
10. On A, press Ready twice, so the match moves on two years without B.
11. On B, press **REJOIN GAME**.
12. Check B lands on the playing screen on the same year as A.
13. Check every price on B's board is the price on A's board.
14. Check B's cash matches what A's rankings show for B.
15. Write down the two years B was away (step 10). The year-by-year page is only on the result screen at the end of the match, so they are checked in step 41.
16. (No step: there is no year-by-year page during the match.)
17. (No step: see step 41.)
18. On both machines, press Ready.
19. Check both boards show the same prices for the new year.

#### D2. The host leaves and B carries on

20. On both machines, press Ready until the year is at least 3 past where D1 ended.
21. Write down the year and five prices from A's board.
22. On A, quit the game entirely to the desktop.
23. Check B stays on the playing screen, with no message saying the game could not continue. (Before S6, C5, B was sent back to the title screen.)
24. Check B's year is the year from step 21.
25. Check the five prices on B are the ones written down in step 21.
26. On B, buy some shares of any company.
27. On B, press Ready.
28. Check the year advances and prices change.
29. Repeat steps 27-28 three more times.

#### D3. Coming back to the match B now hosts

30. Start the game on A.
31. On A, press **REJOIN GAME**.
32. Check A lands on the playing screen, on B's year.
33. Check every price on A's board is the price on B's board.
34. Check A's cash is the figure A had before quitting in step 22.
35. Write down the year of the handover (step 21), for step 41.
36. (No step: the year-by-year page is checked at the end, in step 41.)

#### D4. Playing on to the end after the handover

37. On both machines, press Ready.
38. Check both boards show the same prices.
39. Repeat steps 37-38 until the match ends.
40. Check both machines show the same final standings.
41. On both machines, open **YEAR BY YEAR** on the result screen and check they show the same figures for every year, including the years from step 15 and the handover year from step 35.

#### What a failure here means

- **Step 13, 19, 33 or 38 showing different prices** is the fault S6 exists to
  prevent: the client's copy of the market differs from the host's. Write down the
  year, the company and both prices, and send the console output from both machines.
  If it only ever happens on two *different* computers, it is the one thing the
  suite cannot test (testing.md, StalkleHeads wire).
- **Step 11 failing with a message**, or step 32: the history or snapshot was
  refused. The message names why; "different content" means the two machines are not
  running the same build.
- **Step 23 sending B to the title screen** means the take-over refusal from S5 is
  still in the build; check both machines have the new one.
- **Step 25 showing different prices** means the year was not carried over at the
  moment of the handover; step 28 going wrong after a correct step 25 means the new
  host is not dealing from the market it was handed.
- **Step 41 differing** is the year-by-year page, which is replayed from the
  host's draws (D178). Send a screenshot of both pages.

<a id="section-e"></a>

### E - Playing StalkleHeads on screen (phase S7) — **passed 2026-11-22, with findings**

**Run on 2026-11-22**, E1-E6, E6 on two Steam accounts on two machines. Every check
passed except step 49. E6 also passed a second leave-and-rejoin with the host two
years ahead. What came back, and what was done about it (decisions.md D183):

- **Step 49 failed:** `<` and `>` walked the companies in id order, not board order.
- **E6 step 62:** a long industry name ran into the regime phrase on the Company tab.
- **Step 52:** with the news panel turned off, the year in review could only be
  reached through ... MORE, which only a long event has; and the panel opened from
  ... MORE showed "Don't show again" unticked when it was on.
- **Asked for:** your holdings listed in a panel beside the board, with selling
  from it, alongside RANKINGS and the desk; buying from every place a single company
  is shown; the trade box fixed in place with S grayed rather than hidden; a sort
  direction marker; lines between the year in review's sections; tooltips on the
  financial terms; a year-on-year change on the Company tab.
- **Asked about:** what the desk is, what breadth is, what "carried into year 9 as
  sentiment" means; whether the Industries tab has room for industry news (S8).

The steps below are as run. Section F re-checks the changes.


Built on 2026-11-22 (decisions.md D179-D182). The suite checks that every tab shows
the right figures, that a client's tabs match the host's line for line, and that
every tab fits the 640 x 360 picture. What it cannot judge is whether the screen
reads well: colors, the text charts, how crowded it feels, whether the year in
review is useful. **This is the first time StalkleHeads is playable.**

Run on a locally exported build containing S7. To check a checkout before
exporting: the folder `src/ui/screens/stalkleheads/` exists.

E1-E5 need one machine and no Steam. E6 needs two Steam accounts on two machines.

#### E1. The base game is unchanged

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **Stalks Stalks Stalks**.
4. Click **START**.
5. Check the screen has the three panels it always had: the stalk board, **Your Stats** and the rankings.
6. Check there are no tabs and no HELD column.
7. Press Escape, then quit to the title screen.

#### E2. The Exchange tab

8. On **SINGLE PLAYER**, set **Game** to **StalkleHeads**.
9. Click **START**.
10. Check there are four tabs under the top bar: **EXCHANGE**, **MARKET**, **INDUSTRIES**, **COMPANY**, with **EXCHANGE** lit.
11. Check the board shows industry headings (for example **CONSUMER GOODS**), each with its companies beneath it.
12. Check each company row shows a short code (SYM) before its name.
13. Check the B buttons are grayed (year 0, trading closed).
14. Press **Ready for New Year**.
15. Check the year reads **1** and the mood line under it shows BULL!!! or BEAR!!! followed by a percentage.
16. Click any industry heading.
17. Check its companies disappear and its marker changes from **-** to **+**.
18. Click the same heading again.
19. Check its companies come back.
20. Click the **P/E** column heading.
21. Check the companies inside each industry are re-ordered by P/E, and no company moves to a different industry.
22. In any company row, type **5** in the quantity box.
23. Click that row's **B**.
24. Check that row's HELD reads **5** and an **S** button has appeared.
25. Check **CASH** on the right went down.
26. Type **5** in the same quantity box and click **S**.
27. Check HELD reads **0** and the **S** button is gone.
28. Check the right-hand side shows **RANKINGS**, **THE DESK** (a list of strategies with percentages) and **SHORT INTEREST**.

#### E3. The Market and Industries tabs

29. Press **Ready for New Year** three times, closing the news panel each time it opens.
30. Click **MARKET**.
31. Check it shows the mood, index level, market P/E, breadth and bond rate.
32. Check **INDEX, BY YEAR** shows one bar per year, numbered from 0.
33. Check **THIS YEAR'S NEWS** shows the same event as the top bar.
34. Check **MOOD, BY YEAR** shows a B or b under each year played and a dot under each year still to come.
35. Click **INDUSTRIES**.
36. Check it lists six industries with this year's move, three-year move, average P/E and a share bar.
37. Click **Food**.
38. Check the chart heading reads **BY YEAR: FOOD** and the list on the right lists Food's companies with their shares.

#### E4. The Company tab

39. Click **EXCHANGE**.
40. Click a company's name.
41. Check the **COMPANY** tab opens on that company.
42. Check the line under the name shows the code, the industry and a phrase such as **SLOWING, 2nd year**.
43. Check **EARNINGS** has a column per year played, up to five, with whole numbers for revenue, expenses and profit.
44. Check **WHY THE PRICE MOVED** shows two prices with an arrow between them, then six lines, then **total**.
45. Click **EXCHANGE** and write down that company's **CHG**.
46. Click **COMPANY**.
47. Check **total** is the figure from step 45.
48. Click **>** three times.
49. Check each click shows the next row of the board.
50. Check **INVESTORS** reads **You** on a company you hold, and **none** on one nobody holds.

#### E5. The year in review

51. Press **Ready for New Year**.
52. Check the news panel opens with **THE YEAR IN REVIEW** above the event.
53. Check it shows the market's move and mood, every industry's move, and four lines below: biggest profit growth, biggest margin decline, biggest dividend cut, the desk piled into. A line may be blank in a year with nothing to report.
54. Check nothing in the panel is cut off or overlapping.
55. Click **Close**.
56. Play on until the match ends.
57. Check every year advances, and no tab ever shows text spilling past its edge.

#### E6. A client sees what the host sees (two machines)

58. On A, set **Game** to **StalkleHeads**, then host an online game.
59. On B, join it from **JOIN GAME**.
60. On A, press **Start**.
61. On both machines, press Ready until the year is 3.
62. On both, click **COMPANY** and pick the same company with **<** and **>**.
63. Check the **EARNINGS** figures and **WHY THE PRICE MOVED** lines are the same on both machines.
64. On both, click **INDUSTRIES**.
65. Check the table is the same on both machines.
66. On B, press Escape, then **Leave Game**, then confirm.
67. On B, press **REJOIN GAME**.
68. Check B's **COMPANY** and **MARKET** tabs show the same as A's.

#### What a failure here means

- **Step 5 or 6 showing tabs** in the base game: the screen is choosing tabs for the wrong match (D180).
- **Step 21 moving a company out of its industry**: the sort is crossing groups (D182).
- **Step 47 not matching**: the ledger's total is not the board's change. Write down the company, both figures and the year.
- **Step 63, 65 or 68 differing**: a figure the client cannot rebuild. Send a screenshot of both screens.
- **Anything cut off**: write down the tab, the step and what was cut.

<a id="section-f"></a>

### F - StalkleHeads after the first play (decisions.md D183) — **passed 2026-11-22, with findings**

**Run on 2026-11-22.** F2's other steps, F3 and F4's sorting passed. What came back,
and what was done about it (decisions.md D184):

- **F1:** the panel should lie over MARKET, INDUSTRIES and COMPANY like a window, in
  a bright border, not push them across; holdings should look like the base game's,
  with SELL only.
- **F2 step 35:** "you hold 3" read as unprofessional; now **HELD 3**.
- **F4:** the sort mark belongs after the caption. Steps 51-56 tested something
  never asked for: the arrows following the board's sort. Reverted; a **COMPANIES**
  list was asked for instead, drawn over the tab.
- **NPC activity** was unreadable: names ran into the action and the position.
  Asked: a way to see which companies the desk holds (the list's NPC column).
- **F5:** tooltips were hard to read over text, too wide, and far from the pointer.
- **Asked:** do BUY and SELL fit on the board? They do now.

The steps below are as run. Section G re-checks the changes.


Re-checks what section E found and asked for. One machine, no Steam. Run on a
locally exported build containing D183. To check a checkout before exporting: the
file `src/ui/screens/stalkleheads/side_panel.tscn` exists.

#### F1. The side panel

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Check **HOLDINGS**, **RANKINGS** and **DESK** buttons sit at the right end of the tab strip, with **HOLDINGS** lit.
6. Check the panel on the right shows **CASH**, **NET** and **YOUR STALKS**, with **none** under it.
7. Click **RANKINGS**.
8. Check the panel shows the rankings.
9. Click **DESK**.
10. Check the panel shows the desk's strategies and **SHORT INTEREST**.
11. Click **HOLDINGS**.
12. Press **Ready for New Year**, closing the news panel if it opens.
13. Click **MARKET**.
14. Check the side panel is gone and the three buttons are still there, none lit.
15. Click **HOLDINGS**.
16. Check the panel opens beside the Market tab, and nothing on the tab is cut off.
17. Click **HOLDINGS** again.
18. Check the panel closes.
19. Click **DESK**.
20. Check the panel opens on the desk.
21. Click **INDUSTRIES**.
22. Check the panel is closed.
23. Click **EXCHANGE**.
24. Check the panel is open.

#### F2. The trade box and holdings

25. On the Exchange tab, check every company row ends in a quantity box, **B**, and a grayed **S**.
26. In the first company row, type **5** in the quantity box.
27. Click that row's **B**.
28. Check the box and the **B** did not move, and the row's **S** is no longer grayed.
29. Check **YOUR STALKS** on the right lists that company's short code with **5**.
30. In that line on the right, type **2** in the quantity box.
31. Click its **S**.
32. Check it now reads **3**, and the board row's HELD reads **3**.
33. Click the short code in the right-hand line.
34. Check the **COMPANY** tab opens on that company, with only **COMPANY** lit in the tab strip.
35. Check the line under the name reads the code, the whole industry name, the regime phrase, then **you hold 3**.
36. Type **3** in the Company tab's quantity box.
37. Click its **S**.
38. Check it reads **you hold 0** and its **S** is grayed.

#### F3. Buying from Industries

39. Click **INDUSTRIES**.
40. Click **Technology**.
41. Check each company in the list on the right has a quantity box, **B** and **S**.
42. Type **1** in the first company's box.
43. Click its **B**.
44. Click **HOLDINGS**.
45. Check that company is in **YOUR STALKS** with **1**.

#### F4. Walking and sorting

46. Click **EXCHANGE**.
47. Click the **P/E** column heading.
48. Check the heading now reads **^P/E** or **vP/E** and is brighter than the others.
49. Click **P/E** again.
50. Check the marker turns over.
51. Write down the first three companies of the board, top to bottom, by short code.
52. Click the first company's name.
53. Click **>** twice.
54. Check the codes shown are the second and then the third you wrote down.
55. Click **<** three times.
56. Check it shows the last company on the board.

#### F5. Tooltips and the year in review

57. On the Company tab, rest the mouse on **margin**.
58. Check a short definition appears.
59. Check **WHY THE PRICE MOVED**'s first line shows a percentage after the two prices.
60. Click **EXCHANGE** and rest the mouse on the **EPS** heading.
61. Check a definition appears.
62. Click **MARKET** and rest the mouse on **breadth**.
63. Check a definition appears.
64. Press Escape.
65. Click **SETTINGS**.
66. Untick **Show the year's news pop-up**.
67. Click **BACK**.
68. Click **BACK TO THE GAME**.
69. Press **Ready for New Year**.
70. Check the news panel does not open.
71. Click the event text in the top bar.
72. Check the news panel opens with **THE YEAR IN REVIEW**.
73. Check **Don't show again** is ticked.
74. Check lines separate the market line, the industries and the four lines below.
75. Check the market line ends **year N sentiment** and a percentage, N being next year.
76. Untick **Don't show again**.
77. Click **Close**.

#### What a failure here means

- **Step 14 or 22 showing the panel open**: the panel is not closing on a tab change.
- **Step 28 moving the box or B**: the trade box is not fixed.
- **Step 34 lighting two tabs**: the tab strip is not releasing the old tab.
- **Step 54 or 56 showing another company**: the arrows are not walking the board.
- **Anything cut off with the panel open**: write down the tab and what was cut.

<a id="section-g"></a>

### G - StalkleHeads after the second play (decisions.md D184) — **passed 2026-11-22, with findings**

**Run on 2026-11-22.** G1-G4 mostly passed; the tooltips read well. What came back,
and what was done about it (decisions.md D185):

- **G1:** the year in review had captions and phrases in lower case. Titles are now
  capitalized, phrases start with a capital, on every StalkleHeads screen.
- **G2:** asked for the company list to sort by its headings (done), and for the
  Company tab's title line to stay on screen while scrolling (pinned).
- **G3:** NPC ACTIVITY's columns were far apart; the trader column is now 30
  characters, under a framed heading.
- **G4:** marking a sort moved a right-aligned heading; and the gap left of a
  heading belongs to it, which looked like the previous heading's. Headings now
  keep a space for the mark and are drawn as cells, lit under the mouse.
  An industry header's tooltip repeated its name; removed.
- **Asked for:** key personnel on the Company tab. Recorded, not scheduled
  (stalkleheads-design.md §14).

The steps below are as run. Section H re-checks the changes.


Re-checks what section F found and asked for. One machine, no Steam. Run on a
locally exported build containing D184. To check a checkout before exporting: the
file `src/ui/screens/stalkleheads/company_picker.tscn` exists.

#### G1. The side panel over the tabs

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Check the panel on the right has a bright green border.
6. Check the board's rows end to the left of that border, none under it.
7. Check each company row ends in a quantity box, **BUY** and a grayed **SELL**.
8. Press **Ready for New Year**, closing the news panel if it opens.
9. In the first company row, type **5** in the quantity box.
10. Click that row's **BUY**.
11. Check **YOUR STALKS** on the right shows that company's short code, **5**, a box and **SELL**, and no **BUY**.
12. Click **MARKET**.
13. Write down the last word you can read at the right end of the **THIS YEAR'S NEWS** text's first line.
14. Click **HOLDINGS**.
15. Check the panel opens with a bright green border, on top of the right side of the tab.
16. Check the text you can still see on the left has not moved.
17. Click **HOLDINGS** again.
18. Check the panel closes and the word from step 13 is still at the end of the line.
19. Click **HOLDINGS**.
20. In the panel's line, type **2** in the box.
21. Click its **SELL**.
22. Check the line now reads **3**.
23. Click the short code in that line.
24. Check the **COMPANY** tab opens on that company and the line under the name ends **HELD 3**.

#### G2. The company list

25. On the Company tab, click **COMPANIES**.
26. Check a list of every company opens on top of the left side of the tab, with a bright green border, below the **COMPANIES** button.
27. Check the company on show is highlighted in the list.
28. Check some companies show a number under **NPC**.
29. Scroll the list to the bottom.
30. Click the last company in the list.
31. Check the list closes and the tab shows that company.
32. Click **COMPANIES**.
33. Click **COMPANIES** again.
34. Check the list closes.
35. Click **>**.
36. Check it shows the first company in the list from step 26.

#### G3. NPC activity

37. Click **COMPANIES**.
38. Click a company with a number under **NPC**.
39. Check **NPC ACTIVITY, LAST YEAR** shows headings **TRADER**, **LAST YEAR** and **NOW**, or the word **none**.
40. If it has headings, check each line shows a trader's name, one word such as **bought** or **shorted**, then a number or **short** and a number.

#### G4. Sorting and tooltips

41. Click **EXCHANGE**.
42. Click the **P/E** column heading.
43. Check it reads **P/E^** or **P/Ev**, the mark after the letters.
44. Rest the mouse on the **EPS** heading.
45. Check the tooltip has a solid background, its text easy to read.
46. Check the tooltip starts at the mouse pointer, not across the screen from it.
47. Click **COMPANY** and rest the mouse on **margin**.
48. Check the tooltip is no wider than about a third of the screen.
49. Click **MARKET** and rest the mouse on **BERRY BONDS**.
50. Check the tooltip touches the mouse pointer.
51. Click **EXCHANGE** and rest the mouse on the **HELD** heading, at the right of the board.
52. Check the tooltip sits beside the pointer, not against the far left of the screen.

#### What a failure here means

- **Step 6 showing a row under the panel**: the board's free column is narrower than the panel.
- **Step 16 or 18 showing text moved**: the panel is pushing the tab, not lying over it.
- **Step 26 covering COMPANIES**: the list starts too high.
- **Step 36 showing another company**: the arrows are not walking the list's order.
- **Steps 45-52**: send a screenshot with the pointer in it.

<a id="section-h"></a>

### H - StalkleHeads after the third play (decisions.md D185) — **passed 2026-11-22, with findings**

**Run on 2026-11-22.** H1-H3 passed. What came back, and what was done about it
(decisions.md D186):

- **H1:** the market line should start **The Market:**. Changed.
- **H2:** a long company description was cut off, and the Company tab is the only
  place it is shown. It is now shown whole and pushes the rest of the tab down.
- **H3:** the headings' captions touched the lines between them. Each now has 2
  pixels either side; PRICE and HELD gained a character, CHG and DIV gave one.

The steps below are as run. Section I re-checks the changes.

Re-checks what section G found and asked for. One machine, no Steam. Run on a
locally exported build containing D185. To check a checkout before exporting: the
file `src/ui/palette.gd` contains the word `sentence_case`.

#### H1. Capitals

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year** twice.
6. Check the news panel's year in review reads **Year 2** at the right, and its market line starts **The market** and has **Market P/E** and **Year 3 sentiment**.
7. Check the four lines below start **Biggest profit growth**, **Biggest margin decline**, **Biggest dividend cut** and **The desk piled into**, and their right-hand words start with a capital.
8. Click **Close**.
9. Click **MARKET**.
10. Check the captions read **Mood**, **Index level**, **Market P/E**, **Breadth**, **BERRY BONDS**, in that order.
11. Click **COMPANY**.
12. Check the earnings captions start with a capital (**Revenue**, **Expenses**) and the year columns read **Year 0**, **Year 1**, **Year 2**.
13. Check **WHY THE PRICE MOVED** lines start with a capital and the last reads **Total**.

#### H2. The Company tab

14. Click **COMPANIES**.
15. Click the **NPC** heading.
16. Check it reads **NPC^** and the list is re-ordered by that column.
17. Click **NPC** again.
18. Check it reads **NPCv** and the companies with the largest numbers are at the top.
19. Click **SYM**.
20. Check the list is in alphabetical order of the short codes.
21. Click the company at the top of the list.
22. Scroll down to **NPC ACTIVITY, LAST YEAR**.
23. Check **COMPANIES**, **<**, the company name and **>** are still at the top.
24. If it shows traders, check the three columns sit close together under a framed heading row: **TRADER**, **LAST YEAR**, **NOW**.

#### H3. The board's headings

25. Click **EXCHANGE**.
26. Check each column heading has a faint line down its right-hand edge.
27. Move the mouse slowly from **P/E** across to **DIV**.
28. Check each heading lights up while the mouse is over it, and the light moves from P/E to DIV at the line between them.
29. Click **P/E**.
30. Check the letters **P/E** did not move and **^** appeared after them.
31. Click **P/E** again.
32. Check it reads **P/Ev** and the letters still did not move.
33. Rest the mouse on an industry name, such as **FOOD**.
34. Check no tooltip appears.

#### What a failure here means

- **Step 23 showing the title line gone**: the title line is scrolling with the tab.
- **Step 28 lighting the wrong heading**: write down which heading lit and where the mouse was.
- **Step 30 or 32 showing the letters moved**: the heading's spare space is missing.

<a id="section-i"></a>

### I - StalkleHeads after the fourth play (decisions.md D186) — **passed 2026-11-22**

**Run on 2026-11-22.** I1-I3 passed. Asked for with it (decisions.md D187): lorem
ipsum descriptions for the companies that have none, the industry chart in green
and red, and no tooltip on a desk trader's name. Section J checks them.

Re-checks what section H found. One machine, no Steam. Run on a locally exported
build containing D186. To check a checkout before exporting: the file
`src/ui/widgets/company_row.gd` contains `PRICE_CHARS: int = 7`.

#### I1. The Market:

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year** twice.
6. Check the year in review's market line starts **The Market:**.
7. Click **Close**.

#### I2. Whole descriptions

8. Click **COMPANY**.
9. Click **COMPANIES**.
10. Click a company with a long name, such as **My Pillow, Your Pillow, We're All Pillows!**.
11. Check the description under the identity line ends in a full stop, not **...**.
12. Check the tables below it start under the description's last line, not over it.
13. Click **>** until you have looked at five more companies.
14. Check none of their descriptions ends in **...**.

#### I3. The board's headings

15. Click **EXCHANGE**.
16. Check there is a gap between each heading's letters and the faint line either side of it: **NAME**, **PRICE**, **HELD** especially.
17. Click **PRICE**.
18. Check **PRICE^** has a gap before the line on its right.
19. Click **PRICE** again.
20. Check **PRICEv** still has the gap.
21. Check each company's price, change, EPS, P/E, dividend and held number still sits under its heading.
22. Find a bankrupt company, if one has gone bankrupt.
23. Check **BANKRUPT** is written in full and the columns after it line up with the rows above.

#### What a failure here means

- **Step 11 or 14 showing ...**: the description still has a line limit.
- **Step 12 showing overlapping text**: the description grew without pushing the rest down.
- **Step 21 showing a figure out from under its heading**: the header and the rows have different widths.

<a id="section-j"></a>

### J - StalkleHeads after the fifth play (decisions.md D187) — **not yet run**

One machine, no Steam. Run on a locally exported build containing D187. To check a
checkout before exporting: the file `src/ui/widgets/chart_widget.gd` contains
`coloured_signed`.

#### J1. The industry chart

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year** four times, closing the news each time.
6. Click **INDUSTRIES**.
7. Click an industry that has both rising and falling years.
8. Check the bars above the **0** line are green and the bars below it are red.
9. Check the numbers, the axis line and the year numbers are not colored.

#### J2. Placeholder descriptions

10. Click **COMPANY**.
11. Click **COMPANIES**.
12. Click **Food Company A**.
13. Check a lorem ipsum paragraph is shown under the identity line.

#### J3. Trader names

14. Click **COMPANIES**.
15. Click a company whose **NPC** number is not blank.
16. Scroll down to **NPC ACTIVITY, LAST YEAR**.
17. Rest the mouse on a trader's name.
18. Check no tooltip appears.

<a id="section-k"></a>

### K - StalkleHeads drawn charts (decisions.md D188) — **not yet run**

One machine, no Steam. Run on a locally exported build containing D188. To check a
checkout before exporting: the file `src/ui/widgets/drawn_chart.gd` exists. Can be
run before or after section J.

#### K1. The index line

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year** five times, closing the news each time.
6. Click **MARKET**.
7. Check **INDEX, BY YEAR** is a green line with a dot for each year, and year numbers under it.
8. Rest the mouse over the dot for year 3.
9. Check a tooltip says **Year 3** and the index level.

#### K2. The Company tab's charts

10. Click **COMPANY**.
11. Check a row of buttons reads **TABLE**, **PRICE**, **SALES**, **MARGIN**, **PER SHARE**, **P/E**, with **TABLE** lit.
12. Check the earnings table is shown as before.
13. Click **PRICE**.
14. Check only **PRICE** is lit, and the table is replaced by one bar per year from year 1: green where the price rose, red where it fell.
15. Check each bar starts at the height where the bar before it ended.
16. Rest the mouse over one bar.
17. Check a tooltip gives that year and the price it moved from and to.
18. Click **SALES**.
19. Check two bars per year, named **Revenue** and **Profit** above the chart.
20. Click **MARGIN**.
21. Check one line, a point for each year.
22. Click **PER SHARE**.
23. Check two bars per year, named **Earnings/share** and **Dividend**.
24. Click **P/E**.
25. Check two lines, named **P/E** and **Industry**.
26. Click **>**.
27. Check the next company is shown and **P/E** is still the chart shown.
28. Click **TABLE**.
29. Check the earnings table is back and nothing below it has moved.

#### K3. The bond

30. Click **COMPANIES**.
31. Click **BERRY BONDS**.
32. Check there is no row of chart buttons.

#### What a failure here means

- **Step 14 showing more than one button lit**: the buttons are not releasing each other.
- **Step 15 showing a gap or a jump**: write down the company and the year.
- **Step 29 showing the tab below moved**: the chart and the table are different heights.

<a id="section-l"></a>

### L - StalkleHeads year in review on the Market tab (decisions.md D189) — **passed 2026-11-23, with findings**

**Run on 2026-11-23.** It looked good, but condensed: no clear sections, and lines
too tight. Done in D190: bright rules between the sections, a gap under the event,
ordinary spacing. Section M checks it.

A trial: if it is not wanted, it is one commit to revert. One machine, no Steam.
Run on a locally exported build containing D189. To check a checkout before
exporting: the file `src/ui/widgets/year_digest_panel.gd` contains `set_narrow`.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **MARKET**.
6. Check there is no **THE YEAR IN REVIEW** yet.
7. Press **Ready for New Year**.
8. Click **Close** on the news.
9. Check the left half shows **THE MARKET** and the index chart, and the right half shows **THIS YEAR'S NEWS** and **MOOD, BY YEAR**.
10. Check **THE YEAR IN REVIEW** is under the mood, with **Year 1** at its right.
11. Scroll down with the mouse over the right half.
12. Check only the right half moves, and the left half stays put.
13. Check the industries are in two columns.
14. Check each line such as **Biggest profit growth** has the company and its figure on the line below it.
15. Check the lines match the ones the news panel showed.
16. Click **... MORE** in the top strip.
17. Check the news panel's year in review looks as it did before.
18. Click **Close**.

#### What a failure here means

- **Step 12 showing the whole tab moving**: the tab, not the right half, is scrolling.
- **Step 15 showing different figures**: write down which line differs.

<a id="section-m"></a>

### M - StalkleHeads Market tab spacing (decisions.md D190) — **passed 2026-11-23**

One machine, no Steam. Run on a locally exported build containing D190. To check a
checkout before exporting: the file `assets/themes/stalks_theme.tres` contains
`SectionRule`.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year**.
6. Click **Close** on the news.
7. Click **MARKET**.
8. Check there is a gap between the event's text and the line saying what it did.
9. Check a bright green line runs between **THIS YEAR'S NEWS** and **MOOD, BY YEAR**.
10. Check a bright green line runs between the mood and **THE YEAR IN REVIEW**.
11. Check the lines inside the year in review are the faint ones, as before.
12. Check no lines of text touch the lines above or below them, on either half.

<a id="section-n"></a>

### N - StalkleHeads owned companies in the company list (decisions.md D191) — **passed 2026-11-23**

One machine, no Steam. Run on a locally exported build containing D191. To check a
checkout before exporting: the file `src/ui/screens/stalkleheads/company_picker.gd`
contains `OWNED_MARK`.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. On **EXCHANGE**, click **BUY** on any company's row.
6. Click **COMPANY**.
7. Click **COMPANIES**.
8. Check the name heading reads **NAME (* OWNED)**.
9. Check the company you bought has **\*** before its name, and no other company does.
10. Check the other names line up with the starred one's first letter.
11. Click **COMPANIES** to close the list.

<a id="section-o"></a>

### O - StalkleHeads private messages (decisions.md D192, D193) — **passed 2026-11-23**

One machine, two copies of the game, no Steam. Run on a locally exported debug build
containing D192 (a release build ignores the launch flags). To check a checkout
before exporting: the file `src/net/message_rules.gd` exists. The two copies are
called **A** (the host) and **B**.

1. Open the folder holding the exported build (`stalks-build`) in File Explorer.
2. Click the address bar, type `powershell` and press **Enter**.
3. In the PowerShell window, type the command below and press **Enter**:

   ```powershell
   .\StalksStalksStalks.exe --host --game=stalkleheads --name=A
   ```

4. In the same PowerShell window, type the command below and press **Enter**:

   ```powershell
   .\StalksStalksStalks.exe --join --name=B
   ```

5. If Windows asks to allow the game through the firewall, click **Allow**.
6. On B, click **READY**.
7. On A, click **START**.
8. On both, click **Close** on the news if it is showing.
9. On A, check the **MESSAGES** tab button ends in a gray square.
10. On A, click **MESSAGES**.
11. Check the list on the right reads **A (you)** and **B**, each with a gray square.
12. On A, click **B** in the list.
13. Check the header reads **Chat with B**.
14. Click the message box.
15. Type `hello <(' ')>` and press **Enter**.
16. Check the chat shows **You: hello <(' ')>** and the box is empty.
17. On B, check the **MESSAGES** button's square is yellow.
18. On B, click **MESSAGES**.
19. Check the square beside **A** is yellow.
20. On B, click **A** in the list.
21. Check the chat shows **A: hello <(' ')>**.
22. Check the square beside **A** and the square on the **MESSAGES** button are gray.
23. On B, click the message box.
24. Type `[url=https://example.com]x[/url] \\server\share` and press **Enter**.
25. On A, check the line shows exactly those characters, square brackets and backslashes included.
26. On A, click on that line.
27. Check nothing opens: no browser, no File Explorer window.
28. On B, click **B (you)** in the list.
29. Check two chats are side by side, and the new one's header reads **Notes - only you see these**.
30. Click the notes' message box.
31. Type `a note` and press **Enter**.
32. Check the notes show **You: a note**.
33. On A, check nothing new arrived in the chat with B, and every square is gray.
34. On B, click **A**'s message box.
35. Type `1` and press **Enter**.
36. Type `2` and press **Enter**.
37. Type `3` and press **Enter**.
38. Type `4` and press **Enter**.
39. Type `5` and press **Enter**.
40. Type `6` and press **Enter**.
41. Check red text under the box reads **Not sent: Too many messages. Wait a few seconds.** and `6` is still in the box.
42. Wait ten seconds.
43. Press **Enter**.
44. Check **You: 6** appears and the red text is gone.
45. On A, check the chat with B shows 1 to 6, each once.
46. Close B's window.
47. On A, click the message box in the chat with B.
48. Type `are you there` and press **Enter**.
49. Check red text says B is not here, and the text stays in the box.
50. Close A's window.

#### What a failure here means

- A square that never turns yellow, or never goes gray: the book's `changed` signal
  is not reaching the screen (`GameplayScreen._on_messages_changed`).
- A message that arrives at the wrong copy, or twice: the relay
  (`HostSession._route_message`).
- Step 27 opening anything is a security fault: stop and report it before playing on.

<a id="section-p"></a>

### P - StalkleHeads from the DEV panel, three players (decisions.md D194) — **passed 2026-11-23**

One machine, three copies of the game, no Steam. Run on a locally exported debug
build containing D194 (a release build has no DEV panel). To check a checkout before
exporting: the file `src/ui/widgets/dev_overlay.tscn` contains `DevGameButton`. The
copies are called **A** (the host), **B** and **C**.

1. Open the folder holding the exported build (`stalks-build`) in File Explorer.
2. Double-click `StalksStalksStalks.exe`. This is A.
3. Double-click `StalksStalksStalks.exe` again. This is B.
4. Double-click `StalksStalksStalks.exe` a third time. This is C.
5. On A, find the **DEV** panel in the top-left corner.
6. Check the button under **Port** reads **Stalks Stalks Stalks**.
7. On A, click that button.
8. Check it now reads **StalkleHeads**.
9. On A, click **HOST**.
10. If Windows asks to allow the game through the firewall, click **Allow**.
11. Check A shows a lobby.
12. On B, click **JOIN** on the DEV panel.
13. On C, click **JOIN** on the DEV panel.
14. Check all three lobbies list three players.
15. On B, click **READY**.
16. On C, click **READY**.
17. On A, click **START**.
18. On all three, click **Close** on the news if it is showing.
19. Check all three show the tabs, including **MESSAGES**.
20. On A, click **MESSAGES**.
21. Check the list shows three players, A's own marked **(you)**.
22. On A, click **B**'s name.
23. Click the message box, type `for B` and press **Enter**.
24. On B, check the **MESSAGES** button's square is yellow.
25. On C, check the **MESSAGES** button's square is gray.
26. On C, click **MESSAGES**.
27. On C, click **B**'s name.
28. Click the message box, type `from C` and press **Enter**.
29. On B, click **MESSAGES**.
30. Check the squares beside **A** and **C** are both yellow.
31. On B, click **A**'s name, then **C**'s name.
32. Check two chats are open: **for B** from A and **from C** from C.
33. On A, check nothing from C arrived: every square is gray.
34. Close all three windows.

<a id="section-q"></a>

### Q - StalkleHeads ALL PLAYERS and blocking (decisions.md D195, D196) — **passed 2026-11-23**; **re-run 2026-12-01 after D280** (rooms over the wire changed how every message travels): passed

One machine, three copies of the game, no Steam. Run on a locally exported debug
build containing D195 and D196. To check a checkout before exporting: the file
`src/ui/widgets/chat_panel.tscn` contains `BlockButton`. The copies are called
**A** (the host), **B** and **C**.

1. Open the folder holding the exported build (`stalks-build`) in File Explorer.
2. Double-click `StalksStalksStalks.exe`. This is A.
3. Double-click `StalksStalksStalks.exe` again. This is B.
4. Double-click `StalksStalksStalks.exe` a third time. This is C.
5. On A, click the button under **Port** on the **DEV** panel until it reads **StalkleHeads**.
6. On A, click **HOST**.
7. If Windows asks to allow the game through the firewall, click **Allow**.
8. On B, click **JOIN** on the DEV panel.
9. On C, click **JOIN** on the DEV panel.
10. On B, click **READY**.
11. On C, click **READY**.
12. On A, click **START**.
13. On all three, click **Close** on the news if it is showing.
14. On all three, click **MESSAGES**.
15. Check the first name in each list is **ALL PLAYERS**.
16. On A, click **ALL PLAYERS**.
17. Check the chat's header reads **Chat with all players**.
18. Check the chat has no **BLOCK** button.
19. Click the message box, type `hello all` and press **Enter**.
20. On B, check the square beside **ALL PLAYERS** is yellow.
21. On C, check the square beside **ALL PLAYERS** is yellow.
22. On A, check the square beside **ALL PLAYERS** is gray.
23. On B, click **ALL PLAYERS**.
24. Check the chat shows **hello all** from A.
25. On C, click **A**'s name.
26. Check the chat with A is empty: the room message did not land here.
27. Check **BLOCK** shows at the right of the chat's header.
28. On C, click **BLOCK**.
29. Check the button now reads **UNBLOCK**.
30. Check the header ends **(blocked)**.
31. Check A's name in C's list is gray and ends **(blocked)**.
32. On A, click **C**'s name.
33. Click the message box, type `secret` and press **Enter**.
34. Check A shows no **Not sent** line.
35. On A, click **ALL PLAYERS**.
36. Click the message box, type `to the room` and press **Enter**.
37. On C, check nothing from A arrived: no square in C's list is yellow.
38. On B, check **to the room** arrived in **ALL PLAYERS**.
39. On C, click **UNBLOCK**.
40. Check A's name in C's list is no longer gray and has no **(blocked)**.
41. On A, type `again` in the chat with C and press **Enter**.
42. On C, check **again** arrived from A, and **secret** did not.
43. Close all three windows.

<a id="section-r"></a>

### R - Messages kept through a host migration (decisions.md D197, D198) — **passed 2026-11-23**; **re-run 2026-12-01 after D280** with two players: the conversations reached the new host, the old host rejoined with no history as expected, and the client's block on the old host still held after it rejoined

Needs Steam: a host migration happens only in a Steam lobby. Three computers (or
accounts), each with a locally exported build containing D197; to check a checkout
before exporting, `src/ui/screens/main/main.gd` contains `_migrating_messages`.
The players are **A** (the host), **B** and **C**.

1. On A, host a StalkleHeads match over Steam.
2. On B, join it.
3. On C, join it.
4. On A, click **START** once B and C are ready.
5. On all three, click **MESSAGES**.
6. On B, click **C**'s name.
7. Click the message box, type `one` and press **Enter**.
8. Check the cursor is still in the box.
9. Type `two` and press **Enter**.
10. Type `three` and click **SEND**.
11. Check the cursor is still in the box.
12. On C, click **B**'s name.
13. Check **one**, **two** and **three** are there.
14. On C, click **ALL PLAYERS**, type `room` and press **Enter**.
15. On B, click **C**'s name, then click **BLOCK**.
16. On A, close the game window.
17. Wait until B and C are back on the playing screen.
18. On whichever of B or C is now the host, click **MESSAGES**.
19. Check its chat with the other one still holds **one**, **two** and **three**.
20. Check **ALL PLAYERS** still holds **room**.
21. On the other of B or C, click **MESSAGES**.
22. Check the same two things.
23. On B, check **C**'s name is still gray and ends **(blocked)**.
24. On C, send B `after`.
25. Check B shows nothing new from C.
26. On B, click **C**'s name, then **UNBLOCK**.
27. On C, send B `again`.
28. Check B shows **again**.
29. Close all the game windows.

<a id="section-s"></a>

### S - StalkleHeads news (decisions.md D199-D203) — **passed 2026-11-23, with findings**

**Run on 2026-11-23.** Every step passed. What came back:

- **Step 13:** the tooltip read strangely; the owner gave its words, now in place.
  Text added to the game is in American spelling (rumor, not rumor).
- **The whispers themselves:** they state facts about this year, which reads like a
  company spotlight, not a rumor. The owner wants them to foreshadow next year
  against expectations, from sources of named reliability. A design question, not a
  layout one; built as stalkleheads-design.md §8.4 (D205, D206), checked as section T.

One machine, no Steam. Run on a locally exported build containing D199; to check a
checkout before exporting, the file `src/sim/news_selector.gd` exists. Every line is
a placeholder that starts with its kind in capitals, such as
**INDUSTRY REPORT: energy, down**. The point is where each shows and how it reads,
not the words.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **MARKET**.
6. Check there is no **WHISPERS** heading and no headline yet: no year has been played.
7. Press **Ready for New Year**.
8. Click **Close** on the news.
9. Click **MARKET**.
10. Check a line starting **MARKET HEADLINE:** sits under **THIS YEAR'S NEWS**, above the event.
11. If a **WHISPERS** heading shows at the top of the right half, check each line under it starts **WHISPER:** and names a company or an industry, not `{company}`.
12. Hover over the word **WHISPERS**.
13. Check a tooltip says whispers are rumors and not all are true.
14. Click **INDUSTRIES**.
15. Check a **NEWS** heading under the members list has a line starting **INDUSTRY REPORT:** naming the selected industry.
16. Click **Food**.
17. Check the report now names **food**.
18. Click **COMPANY**.
19. Check a **NEWS** section above **INVESTORS** has a line starting **EARNINGS:** with this company's name in it.
20. Click **>** until **NPC ACTIVITY** lists at least one trader.
21. Check a fainter, indented line under the trader's row starts **NPC CHATTER:**.
22. Click **DESK** on the side panel.
23. Scroll to the bottom of the DESK page.
24. Check a **CHATTER** list names each trader that acted, each followed by its **NPC CHATTER:** line.
25. Press **Ready for New Year** four more times, clicking **Close** on the news each time.
26. Click **MARKET**.
27. Check the headline still sits above the event, and nothing overlaps.
28. Close the game window.

<a id="section-t"></a>

### T - StalkleHeads whispers that foretell next year (decisions.md D205, D206) — **passed 2026-11-23, with findings**

**Run on 2026-11-23.** Every whisper step passed. What came back:

- **Steps 6 and 13:** whispers showed in year 0, and again in the history as ABOUT
  YEAR 1. Nobody can trade in year 0, so a whisper about year 1 cannot be used.
  Fixed by D207 (none before the end of year 1), checked as section U. The steps
  below are as run; with D207, steps 6-14 now find no whispers.


One machine, no Steam. Run on a locally exported build containing D205; to check a
checkout before exporting, the file `src/sim/whisper_rules.gd` exists. Every whisper
is still a placeholder, such as **WHISPER: Food, much worse**; the last words are
the outcome it foretells for next year.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **MARKET**.
6. Check **WHISPERS** shows two lines before any year has been played.
7. Check each line starts with a faint source name: **Rock Solid**, **Credible**, **Hit-or-miss**, **Questionable** or **Gossip**.
8. Check the words of both lines start at the same place, whatever the source.
9. Hover over the word **WHISPERS**.
10. Check the tooltip reads "Whispers from the Avenue. Rumors circulating around the Market." and "Most are true, but some are not. Can you find the truth?"
11. Check a **VIEW HISTORY** button sits under the whispers.
12. Click **VIEW HISTORY**.
13. Check a **WHISPER HISTORY** panel covers the right half, with **ABOUT YEAR 1** and the same two whispers.
14. Check each whisper has **Outcome: not known yet** under it.
15. Click **CLOSE**.
16. Press **Ready for New Year**.
17. Click **Close** on the news.
18. Click **MARKET**.
19. Click **VIEW HISTORY**.
20. Check **ABOUT YEAR 2** is at the top, its whispers marked **Outcome: not known yet**.
21. Check **ABOUT YEAR 1** is below it, each whisper now with an outcome such as **Outcome: better than expected**.
22. Click **EXCHANGE**.
23. Click **MARKET**.
24. Check the history panel is closed and the current whispers show.
25. If neither whisper names a company, press **Ready for New Year**, click **Close**, click **MARKET**, and repeat until one does.
26. Note the company's name.
27. Click **COMPANY**.
28. Click **>** until the company you noted is shown.
29. Check its **NEWS** section shows the same whisper, with its source before it.
30. Close the game window.

<a id="section-u"></a>

### U - No StalkleHeads whispers in year 0 (decisions.md D207) — **passed 2026-11-23**

**Run on 2026-11-23.** Every step passed.

One machine, no Steam. Run on a locally exported build containing D207; to check a
checkout before exporting, `src/sim/news_selector.gd` contains `FIRST_WHISPER_YEAR`.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **MARKET**.
6. Check there is no **WHISPERS** heading.
7. Check there is no **VIEW HISTORY** button.
8. Press **Ready for New Year**.
9. Click **Close** on the news.
10. Click **MARKET**.
11. Check **WHISPERS** shows two lines.
12. Click **VIEW HISTORY**.
13. Check only **ABOUT YEAR 2** is listed.
14. Close the game window.

<a id="section-v"></a>

### V - StalkleHeads news redesign (decisions.md D208-D214) — **run 2026-11-27, passed with findings**

**Result:** every step passed. Findings, all built as D218 and re-checked as
section W: the industry chart's bars stretched to fill its width (one bar across
the screen in year 1, halved in year 2) where they should keep one width and grow
to the right, and the owner preferred the earlier text look; the squeeze-ends
whisper took one of the two whisper slots each year a squeeze ran; whispers began
**WHISPER:**.

One machine, no Steam. Run on a locally exported build containing D215; to check a
checkout before exporting, the file `src/sim/report_writer.gd` exists. The EARNINGS
and INDUSTRY REPORT lines are written by code. Every other line except the twelve
market news headlines, the industry headlines and the company news ported from the
base game's events is still a placeholder, such as **IN THE NEWS: strYker!!!, up**.

**The headline and the Exchange**

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Set **Years** to **30**.
5. Click **START**.
6. Press **Ready for New Year**.
7. Check the news panel shows one of the twelve market headlines, with no **MARKET HEADLINE:** in front of it.
8. Click **Close** on the news.
9. Check the top strip shows the same headline.
10. Check the line under it is empty, not "No special event this year."
11. Click **MARKET**.
12. Check **THIS YEAR'S NEWS** shows the same headline.
13. Check the whisper heading reads **WHISPERS FROM THE AVENUE**.
14. Click **EXCHANGE**.
15. Click a company row's price, away from its ticker and name.
16. Check the Exchange is still shown.
17. Click the same row's ticker.
18. Check the **COMPANY** tab opens on that company.

**The Company tab**

19. Check **NEWS** starts with a faint **EARNINGS** heading.
20. Check the line under it reads like "Mafia HUD Scam's revenue fell 14%, far worse than expected (-3%). The company is in distress and losing revenue.", naming this company.
21. Check the regime in its last sentence matches the one shown at the top of the tab.
22. Check a faint **IN THE NEWS** heading follows, with one line under it, and that no line starting **EARNINGS:** is shown.
23. Click **>** until **Mafia HUD Scam** is shown.
24. Check its **IN THE NEWS** line is one of the base game's Mafia events, with no price change written after it.

**The Industries tab**

25. Click **INDUSTRIES**.
26. Check a **FROM THE HEADLINES** heading is shown, with the industry's headline under it.
27. Check an **INDUSTRY REPORT** heading follows, with a line like "Energy fell, worse than expected. Expected to rise next year.", naming the selected industry.
28. Check the **BY YEAR** chart shows one bar, captioned **1**.
29. Press **Ready for New Year**.
30. Click **Close** on the news.
31. Repeat steps 29 and 30 five more times, to year 7.
32. Click **INDUSTRIES**.
33. Check **BY YEAR** shows a bar for each year from 1 to 7, each captioned with its year.
34. Hover over the year 7 bar.
35. Check the tooltip names year 7 and the industry's move.

**Short interest and the squeeze**

36. Look at **SHORT INTEREST** in the side panel.
37. Check each entry is a ticker and a percent, such as **STRYK 12%**, not a share count.
38. Hover over a percent.
39. Check the tooltip gives the number of shares sold short.
40. If no entry ends **FLAGGED** or **SQUEEZED**, press **Ready for New Year**.
41. Click **Close**.
42. Repeat steps 40 and 41 until an entry ends **FLAGGED** or **SQUEEZED**, up to year 20.
43. If none did by year 20, write down "no squeeze seen" and skip to step 59.
44. Note the company, and whether it says **FLAGGED** or **SQUEEZED**.
45. Click **MARKET**.
46. Check one of the two whispers names that company and has the source **Questionable**.
47. Check the other whisper is about something else.
48. If it said **SQUEEZED**, skip to step 54.
49. Press **Ready for New Year**.
50. Click **Close**.
51. Repeat steps 49 and 50 until **THIS YEAR'S NEWS** shows a short squeeze, or the company is no longer **FLAGGED**, up to five years. If no squeeze showed, skip to step 59.
52. Check **THIS YEAR'S NEWS** has the market headline first, with the squeeze as its own item under it.
53. Check the squeezed company's entry under **SHORT INTEREST** now ends **SQUEEZED**.
54. Press **Ready for New Year**.
55. Click **Close**.
56. Repeat steps 54 and 55, watching that company's percent, until **THIS YEAR'S NEWS** says **Short squeeze over**, up to five years.
57. Check the percent fell each year, and the company left the **SHORT INTEREST** list the year before the squeeze came off.
58. Click **MARKET**, click **VIEW HISTORY**, and check the squeeze whisper shows **Outcome: it happened** or **Outcome: it did not happen**.
59. Close the game window.

**Not checked here:** a market news line that moves a price. No shipped line has an
amount yet; `test_earnings_year_resolver.gd` covers company and industry effects.

<a id="section-w"></a>

### W - The industry chart as text, and squeeze whispers on top (decisions.md D218) — **run 2026-11-27, passed with findings**

**Result:** every step passed. Findings, built as D219 and re-checked as section X:
the chart was too short; the final year had no whispers; the squeeze-ends whisper
came every year of a squeeze.

One machine, no Steam. Run on a locally exported build containing D218; to check a
checkout before exporting, `src/ui/widgets/chart_widget.gd` contains
`show_signed_bars_to_fit`.

**The industry chart**

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Set **Years** to **30**.
5. Click **START**.
6. Press **Ready for New Year**.
7. Click **Close** on the news.
8. Click **INDUSTRIES**.
9. Check **BY YEAR** is a text chart: block bars, a **|** axis down the left and a dashed **0+-----** line across.
10. Check there is one narrow bar at the left, captioned **1**, not one bar across the chart.
11. Hover over the bar.
12. Check the tooltip names year 1 and the industry's move.
13. Press **Ready for New Year**.
14. Click **Close**.
15. Click **INDUSTRIES**.
16. Check a second bar sits to the right of the first, and the first is as wide as before.
17. Repeat steps 13 to 15 until the bars reach the right edge of the chart's half of the tab.
18. Note the first year shown.
19. Repeat steps 13 to 15 once more.
20. Check the first year shown is one later than the year noted, and the latest year is at the right.
21. Check every bar is still the same width.

**Whispers**

22. Click **MARKET**.
23. Check no whisper begins **WHISPER:**.
24. Look at **SHORT INTEREST** in the side panel.
25. If no entry ends **FLAGGED** or **SQUEEZED**, press **Ready for New Year**.
26. Click **Close**.
27. Click **MARKET**.
28. Repeat steps 25 to 27 until an entry ends **FLAGGED** or **SQUEEZED**, or the match ends.
29. If the match ended first, write down "no squeeze seen" and skip to step 31.
30. Check **WHISPERS FROM THE AVENUE** shows three whispers: one from **Questionable** about that company, and two about other subjects.
31. Close the game window.

<a id="section-x"></a>

### X - A taller industry chart, final-year whispers, a squeeze of no fixed length (decisions.md D219, D220) — **run 2026-11-27, passed**

**Result:** every step passed. Squeezes seen: one fired in year 21 and ended in
year 22 with no crash whisper heard (a chance, D220); one fired in year 25, held
in years 26 and 27 with a Questionable crash whisper each year, and ended in year
28. Request, built as D222 and checked as section Y: clicking a ticker under
SHORT INTEREST should open its company.

One machine, no Steam. Run on a locally exported build containing D220; to check a
checkout before exporting, `src/sim/short_interest_rules.gd` contains
`end_chance_percent`.

**The chart**

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Set **Years** to **30**.
5. Click **START**.
6. Press **Ready for New Year**.
7. Click **Close** on the news.
8. Click **INDUSTRIES**.
9. Check the **BY YEAR** chart has three rows above the dashed **0+** line and three below it.

**The squeeze**

10. Press **Ready for New Year**.
11. Click **Close**.
12. Repeat steps 10 and 11 until an entry under **SHORT INTEREST** ends **SQUEEZED**, up to year 25.
13. If none did by year 25, write down "no squeeze seen" and skip to step 25.
14. Note the company and its percent.
15. Press **Ready for New Year**.
16. Check the news says either **Short squeeze holds** or **Short squeeze over** for that company.
17. Click **Close**.
18. If it said **Short squeeze over**, skip to step 23.
19. Check the company's percent under **SHORT INTEREST** is lower than the one noted.
20. Note the new percent.
21. Click **MARKET**.
22. Repeat steps 15 to 21 until the news says **Short squeeze over**, up to year 29.
23. Write down how many years the squeeze lasted, counting the year it fired.
24. Click **MARKET**, click **VIEW HISTORY**, and check any whisper that the squeeze was ending has the source **Questionable**.

**The final year**

25. Press **Ready for New Year**.
26. Click **Close**.
27. Repeat steps 25 and 26 until the top strip shows year 30.
28. Click **MARKET**.
29. Check **WHISPERS FROM THE AVENUE** shows at least two whispers.
30. Press **Ready for New Year**.
31. Check the final results are shown.
32. Close the game window.

<a id="section-y"></a>

### Y - A short interest entry opens its company (decisions.md D222) — **passed 2026-11-27**

One machine, no Steam. Run on a locally exported build containing D222; to check a
checkout before exporting, `src/ui/screens/stalkleheads/side_panel.gd` contains
`_on_short_row_pressed`.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year**.
6. Click **Close** on the news.
7. Repeat steps 5 and 6 until an entry shows under **SHORT INTEREST**.
8. Click **DESK** on the side panel if it is not showing.
9. Note the ticker of the first entry under **SHORT INTEREST**.
10. Click that entry.
11. Check the **COMPANY** tab opens on the company with that ticker.
12. Close the game window.

<a id="section-z"></a>

### Z - The News Flow tab, read-only (decisions.md D224) — **passed 2026-11-27**, on the second run

One machine, the **editor**, not an exported build: the tab is part of the
editor and is never in the game. Needs a checkout that contains
`addons/news_flow_chart/plugin.gd`. Steps 19-27 put one temporary `requires` into
`market.tres` without saving it, because no shipped news item is in a chain yet;
steps 36-41 take it out again without quitting, so nothing else open in the
editor is lost.

**Open the tab**

1. Open the project in the Godot editor (the plain `.exe`, not `_console.exe`).
2. Look along the top of the editor, at **2D**, **3D**, **Script** and **AssetLib**.
3. Check that a **News Flow** tab sits beside them.
4. If it is missing: click **Project** in the menu bar, then **Project Settings...**.
5. Click the **Plugins** tab of that window.
6. Tick **Enable** on the **News Flow Chart** row.
7. Close the window, and check that **News Flow** is now at the top.
8. Click **News Flow**.
9. Check the left side shows **Chains** (empty) and **News items** (a long list of ids).
10. Check the bottom reads **Problems: none**.

**One box**

11. Click in the search box under **News items**.
12. Type `crash`.
13. Check that only ids or lines containing "crash" are left, `mkt_bear_crash_1` among them.
14. Click `mkt_bear_crash_1`.
15. Check one box appears, titled **Market news**, showing `mkt_bear_crash_1`, `Mood: Bear  ·  Move: Crash` and the start of its headline.
16. Click the box.
17. Check the right side lists its fields: **Id**, **Mood** = Bear, **Move** = Crash, **Headline**, and the rest down to **Requires** = (empty).
18. Check none of the values on the right can be clicked into or typed in.

**A chain**

19. Click **2D** at the top, to leave the tab.
20. In the **FileSystem** panel (bottom left), open **res://** > **src** > **data** > **news**.
21. Double-click **market.tres**. The **Inspector** panel (right) shows it.
22. In the Inspector, click **Market News** to open the list.
23. Click the first entry in the list to open it.
24. Note its **Id**.
25. Click **Requires** to open it, then click **+ Add Element**.
26. Click the new empty box and type `whisp_crash_1`.
27. Press **Enter**. Do **not** save.
28. Click **News Flow** at the top.
29. Check **Chains** now lists `whisp_crash_1`.
30. Click `whisp_crash_1` in **Chains**.
31. Check two boxes appear, **Whisper** `whisp_crash_1` on the left and the id from step 24 on the right, joined by a line with an arrowhead on the right-hand end.
32. Check neither box has empty space below its words.
33. Drag the right-hand box somewhere else, and leave it selected.
34. Click **Arrange** (top left of the tab).
35. Check both boxes go back to left-to-right order. The chart's own toolbar has no arrange button.

**Put it back**

36. Click **2D** at the top.
37. In the Inspector, find the **Requires** you opened in step 25.
38. Set its **Size** to `0` and press **Enter**.
39. Click **News Flow**, and check **Chains** is empty again.
40. Open PowerShell in the project folder and run `git status --short src/data/news`.
41. Check it prints nothing.

If the editor later asks whether to save `market.tres`, saving is harmless: its
contents are the same as the file's.

**Report:** whether the tab appeared without step 4, and any step that did not
match.

**Run 2026-11-27, findings:**

- The tab, the lists, a box, the details panel and Problems all worked.
- The arrow was a plain line, with nothing to say which way it ran. **Fixed:**
  an arrowhead on the end that requires (`NewsChartCanvas`).
- The Whisper box stood far taller than its words, empty below them. **Fixed:**
  each box is shrunk to its contents before arranging; a test checks it.
- `GraphEdit`'s own **arrange selected nodes** button did nothing with one box
  selected, which is how Godot's button works. **Fixed:** that button is hidden;
  the tab's **Arrange** arranges every box whatever is selected.
- The old steps ended by quitting with **Don't Save**, which also throws away
  unsaved changes in every other open scene. **Fixed:** steps 36-41 now undo the
  edit in the Inspector instead.
- **Second run, after the fixes: every step passed.**

<a id="section-aa"></a>

### AA - The News Flow tab: creating, editing and linking (decisions.md D225-D229) — **passed 2026-11-27**, on the fifth run

**The first run** passed linking, the loop, editing, naming, saving and putting
the books back. Its findings, each changed in D226:

- creating an item needed a right-click on the chart;
- an item could not be dragged from the news item list onto the chart;
- every new box landed on top of the first;
- chains should read top to bottom, not left to right;
- step 21 named only market.tres as unsaved, but companies.tres was unsaved
  too. That was the step's mistake, not the tool's: company news naming one
  company goes in `companies.tres`, and only company news for **(any)** goes in
  `market.tres`.

**The second run** passed everything but drawing the arrows. Its findings,
each changed in D227:

- arrows were still drawn from a right-hand dot to a left-hand dot although
  the chart reads top to bottom; any dot to any dot was asked for, the box
  pressed first being the one required;
- Arrange lined the third row up in columns under the second, instead of
  branching out under the one item each follows;
- an industry headline for **(any)** made an empty box and the errors "Array is
  in read-only state" and "Cannot call method 'get' on a null value";
- an arrow could not be selected and deleted with the Delete key.

**The third run** stopped at drawing the arrows. The line being dragged ran
from the side of one box to the side of the other, nowhere near the mouse, and
after a screenshot taken mid-drag it stayed stuck to the mouse until the next
click. Both are changed in D228.

**The fourth run** passed every step but one: a selected arrow looked the same
as every other, so with several on the chart it was not clear which was
selected. It is now drawn orange (D229). Only that step, under **Edit and
remove**, needed running again, and it passed on the fifth run.

The steps below are as run the fourth time, with that step updated.

One machine, the **editor**. Needs a checkout that has
`addons/news_flow_chart/ui/news_chart_canvas.gd` containing `_dot_of`. This builds a chain of five
throwaway items in the real books, saves it, checks it survives closing the
editor, and then puts the books back with git (steps 91-95). **Save any work in
open scenes before you start.**

**Make five items**

1. Open the project in the Godot editor.
2. Click **News Flow** at the top.
3. Click **+ New news item**, then **Market news**.
4. Check the right side reads **New market news**, its **Id** reads **(given on Create)**, and **Create** and **Cancel** are at the bottom.
5. Set **Mood** to **Bear**.
6. Set **Move** to **Crash**.
7. Click in the **Headline** box and type `test one`.
8. Click **Create**.
9. Check a **Market news** box appears with the id `mkt_bear_crash_3`, and the toolbar reads **Created mkt_bear_crash_3.** and **Unsaved: market.tres**.
10. Click **+ New news item**, then **Industry headline**.
11. Set **Industry Id** to **Energy (energy)**. Its list should hold **(any)** and the six industries.
12. Set **Move** to **Down**.
13. Click in the **Text** box and type `test two`.
14. Click **Create**.
15. Check a second box appears, `ind_energy_down_` followed by a number, beside the first and not on top of it.
16. Right-click an empty part of the chart, well below the two boxes.
17. Check a menu opens listing five new items, **New market news** first.
18. Click **New company news**.
19. Leave **Company Id** at **(any)**. Set **Move** to **Crash**.
20. Click in the **Text** box and type `test three`.
21. Click **Create**.
22. Check the `test three` box appears where you right-clicked.
23. Click **+ New news item**, then **Company news**.
24. Leave **Company Id** at **(any)**. Set **Move** to **Crash**.
25. Click in the **Text** box and type `test four`.
26. Click **Create**.
27. Repeat steps 23-26, typing `test five`.
28. Check five boxes are on the chart, none on top of another.
29. Check the toolbar names **market.tres** and **energy.tres** as unsaved. Not **companies.tres**: company news for **(any)** goes in market.tres; only company news naming one company goes in companies.tres.
30. Click **Arrange**.

**Draw the arrows**

31. Over an empty part of the chart, press and hold the **middle** mouse button (the wheel), move the mouse a little to the left, and let go. The whole chart slides: it is now scrolled.
32. Press and hold on the dot at the bottom middle of the **Market news** box.
33. Still holding, move the mouse to an empty part of the chart.
34. Check a line runs from the dot you pressed to the mouse, with its head at the mouse.
35. Still holding, move the mouse onto the dot at the top middle of the **Industry headline** box.
36. Check the line now ends on that top dot, not on the side of the box.
37. Let go.
38. Check an arrow appears from the bottom of the **Market news** box to the top of the **Industry headline** box, its head pointing down.
39. Press on the dot at the **top** middle of the **Market news** box, drag into the middle of the `test three` box, and let go. The box pressed first is the one required, whichever of its dots you press and wherever on the other box you let go.
40. Check an arrow runs from the **Market news** box down to `test three`.
41. Press on the **Industry headline** box's bottom dot, drag to the **bottom** dot of the `test four` box, and let go.
42. Press on the **Industry headline** box's top dot, drag onto the `test five` box, and let go.
43. Click **Arrange**.
44. Check the chart is a tree: the market box at the top; `test three` and the industry headline side by side below it; `test four` and `test five` side by side below the industry headline, centered under it and not under `test three`; every arrowhead pointing down.
45. Check **Chains** on the left lists `mkt_bear_crash_3`.

**A loop is refused**

46. Press on the `test five` box's bottom dot, drag onto the **Market news** box, and let go.
47. Check no arrow appears and the toolbar says it would make a loop.

**Edit and remove**

48. Click the `test four` box.
49. Check **Requires** on the right lists the industry headline's id with a **Remove** button.
50. Click in its **Text** box and add ` edited` to the end.
51. Check the box on the chart shows `test four edited` as you type.
52. Click **Add a requirement...** under **Requires** and pick `mkt_bear_crash_3`.
53. Check a second arrow now runs from the market box to `test four`.
54. Click on the arrow from the market box to `test four`, on the line itself.
55. Check that arrow turns orange, and every other arrow stays white.
56. Press **Delete**.
57. Check that arrow is gone, the one from the industry headline stays, and **Requires** for `test four` lists only the industry headline.

**Name and save**

58. Click `mkt_bear_crash_3` under **Chains**.
59. Click the **Chain name** box in the toolbar, delete what is there, and type `Test chain`.
60. Click **Rename chain**.
61. Check **Chains** now reads **Test chain**, and the toolbar adds **news_chains.cfg** to the unsaved files.
62. Click an empty part of the chart, then press **Ctrl+S**.
63. Check the toolbar reads **Saved.** with nothing unsaved, and the bottom reads **Problems: none**.
64. Click the `test five` box.
65. Click at the end of its **Text** box and type ` again`.
66. Click **Scene** in the menu bar, then **Quit**.
67. Check the editor asks whether to save the News Flow tab's changes to the news books.
68. Click **Cancel**, so the editor stays open.
69. Click **Save** in the tab's toolbar.
70. Check the toolbar reads **Saved.**

**Close and reopen**

71. Click **Scene**, then **Quit**. It should close without asking about the news.
72. Open the project again.
73. Click **News Flow**, then **Test chain** under **Chains**.
74. Check the five boxes and the four arrows are as in step 44, with `test four edited` and `test five again`.
75. In PowerShell, in the project folder, run `git diff src/data/news | Select-String "uid="`.
76. Check it prints nothing: the books kept their `uid` lines.

**Drag one in from the list**

77. In the news item list on the left, press and hold on any item that is not one of the five test items.
78. Still holding the button, move the mouse onto an empty part of the chart, and let go.
79. Check that item's box appears where you let go, and the five test boxes are still there.
80. Click once on a different item in the news item list, one that is not on the chart.
81. Check the chart changes to show that item, with its chain if it has one.

**An industry headline for any industry**

82. Right-click an empty part of the chart.
83. Click **New industry headline**.
84. Leave **Industry Id** at **(any)**. Set **Move** to **Crash**.
85. Click in the **Text** box and type `test`.
86. Click **Create**.
87. Check its box shows **Industry headline**, the id `ind_any_crash_` followed by a number, and `test`, and the toolbar reads **Unsaved: market.tres**.
88. Click **Output** at the bottom of the editor.
89. Check it shows no red error about a read-only array.
90. Click **Save** in the tab's toolbar.

**Put it back**

91. In the editor, click **Scene**, then **Quit**. It should close without asking about the news.
92. In PowerShell, in the project folder, run `git checkout -- src/data/news`.
93. Run `Remove-Item src/data/news_chains.cfg`.
94. Run `git status --short src`.
95. Check it prints nothing.

**Report:** any step that did not match, and anything awkward to do with the
mouse - dragging an arrow onto a small dot is the part most likely to need work.

<a id="section-ab"></a>

### AB - The News Flow tab: delete, undo, and the dropdowns in the Inspector (decisions.md D230) — **passed 2026-11-27**, on the first run

Every step passed on the first run. Its one finding was a question, not a
fault: Delete on a box deleted the item from its book, where the owner wanted
it only taken out of the chain. D231 changed that, and section AC checks it.
Steps 51-70 below describe the tool as it was then: since D231, Delete on a
box is **Remove from tree**, deleting is on the box's right-click menu, and
the **Delete news item** button is gone.

One machine, the **editor**. Needs a checkout that has
`addons/news_flow_chart/editor/id_dropdown_inspector.gd`. This makes two
throwaway items in the real books, undoes and redoes edits to them, deletes
them, saves, and then puts the books back with git (steps 91-96). **Save any
work in open scenes before you start.**

"Click an empty part of the chart" means a spot on the chart with no box and
no arrow under the mouse. Ctrl+Z only reaches the tab's edits when no text box
has the keyboard; clicking the chart makes sure of that.

**Make two items**

1. Open the project in the Godot editor.
2. Click **News Flow** at the top.
3. Click **+ New news item**, then **Market news**.
4. Set **Mood** to **Bear**.
5. Set **Move** to **Crash**.
6. Click in the **Headline** box and type `test one`.
7. Click **Create**.
8. Check a **Market news** box appears with the id `mkt_bear_crash_3`.
9. Click **+ New news item**, then **Company news**.
10. Leave **Company Id** at **(any)**.
11. Set **Move** to **Crash**.
12. Click in the **Text** box and type `test two`.
13. Click **Create**.
14. Check a second box appears, with an id starting `cnews_any_crash_`. Write the id down.

**Undo and redo on the chart**

15. Click an empty part of the chart.
16. Press **Ctrl+Z**.
17. Check the `test two` box is gone.
18. Press **Ctrl+Y**.
19. Check the `test two` box is back, with the id you wrote down.
20. Press on the dot at the bottom middle of the **Market news** box, drag onto the `test two` box, and let go.
21. Check an arrow runs from the market box down to `test two`.
22. Click an empty part of the chart.
23. Press **Ctrl+Z**.
24. Check the arrow is gone.
25. Press **Ctrl+Y**.
26. Check the arrow is back.
27. Click **Scene** in the menu bar at the top left, then **Undo**.
28. Check the arrow is gone.
29. Click **Scene**, then **Redo**.
30. Check the arrow is back.

**Undo a field, and Ctrl+Z inside a text box**

31. Click the **Market news** box.
32. Set **Mood** to **Bull**.
33. Click an empty part of the chart.
34. Press **Ctrl+Z**.
35. Check **Mood** on the right reads **Bear** again.
36. Click at the end of the **Headline** box, after `test one`.
37. Type ` edited`, in one go.
38. Check the box on the chart shows `test one edited`.
39. Without clicking anywhere else, press **Ctrl+Z**.
40. Check some or all of ` edited` is taken back in the **Headline** box, and the box on the chart shows the same words. This is the text box's own undo, as in any Godot text box.
41. Click an empty part of the chart.
42. Press **Ctrl+Z** once, and again until the **Headline** box reads `test one`. Stop as soon as it does. Typing without a pause is one edit, so this usually takes two presses: one for what step 39 put back, one for the typing.
43. Check the box on the chart shows `test one`, and the arrow to `test two` is still there.

**Undo a chain name**

44. Click `mkt_bear_crash_3` under **Chains** on the left.
45. Click the **Chain name** box in the toolbar, delete what is there, and type `Test chain`.
46. Click **Rename chain**.
47. Check **Chains** now reads **Test chain**.
48. Click an empty part of the chart.
49. Press **Ctrl+Z**.
50. Check **Chains** reads `mkt_bear_crash_3` again.

**Delete an item with an arrow**

51. Click the `test two` box.
52. Press **Delete**.
53. Check a window titled **Delete news item** opens, asking to delete the id you wrote down and naming `mkt_bear_crash_3`.
54. Click **Cancel**.
55. Check the `test two` box and its arrow are still there.
56. Click the `test two` box.
57. Press **Delete**.
58. Click **Delete** in the window.
59. Check the `test two` box and its arrow are gone, and the toolbar reads **Deleted** with the id, and lists **news_retired_ids.txt** as unsaved.
60. Click an empty part of the chart.
61. Press **Ctrl+Z**.
62. Check the `test two` box is back where it was, with its arrow from the market box.
63. Press **Ctrl+Y**.
64. Check the `test two` box is gone again, and no window asked first.

**Delete an item with no arrows**

65. Click the **Market news** box.
66. Click **Delete news item** at the bottom of the right-hand side.
67. Check the box is gone at once, with no window.
68. Click an empty part of the chart.
69. Press **Ctrl+Z**.
70. Check the **Market news** box is back.

**Save**

71. Click **Save** in the tab's toolbar.
72. Check the toolbar reads **Saved.** with nothing unsaved, and the bottom reads **Problems: none**.
73. In PowerShell, in the project folder, run `git diff src/data/news_retired_ids.txt`.
74. Check it adds one line: the id you wrote down.

**The dropdowns in the Inspector**

75. In the **FileSystem** panel at the bottom left, double-click **src**, then **data**, then **news**.
76. Double-click **companies.tres**.
77. In the **Inspector** on the right, click the button beside **Company News** (it reads **Array[CompanyNews]** and a size) to open the list.
78. Click the first entry in the list, on the word **CompanyNews**, to open that news item.
79. Check **Company Id** is a dropdown showing a company's name with its id in brackets.
80. Click **Company Id**.
81. Check the list starts with **(any)** and then names every company.
82. Press **Escape** to close the list.
83. Check **Requires** shows a dropdown reading **Add a requirement...**.
84. Click **Add a requirement...** and pick any id.
85. Check that id now appears above the dropdown with a **Remove** button.
86. Press **Ctrl+Z**.
87. Check the id is gone from **Requires**.
88. Double-click **market.tres** in the FileSystem panel.
89. In the Inspector, click the button beside **Market News**, then the first entry's **MarketNews**.
90. Check **Target Company** is a dropdown starting with **(none)**, and **Target Industry** one too.

**Put it back**

91. Click **Scene**, then **Quit**.
92. If it asks whether to save anything, click **Don't Save**. Nothing from this test should be kept.
93. In PowerShell, in the project folder, run `git checkout -- src/data/news src/data/news_retired_ids.txt`.
94. Run `Remove-Item src/data/news_chains.cfg -ErrorAction SilentlyContinue`.
95. Run `git status --short src`.
96. Check it prints nothing.

**Report:** any step that did not match, and how Ctrl+Z inside a text box
(step 40) felt next to Ctrl+Z on the chart.

<a id="section-ac"></a>

### AC - The News Flow tab: Delete removes a box from its tree, right-click to delete the item (decisions.md D231) — **passed 2026-11-27**, on the first run

One machine, the **editor**. Needs a checkout whose
`addons/news_flow_chart/ui/news_chart.gd` contains `remove_from_tree`. This
makes three throwaway items in the real books, takes them out of their chain in
each of the ways there are, and puts the books back with git (steps 62-66).
**Save any work in open scenes before you start.**

As in section AB, "click an empty part of the chart" means a spot with no box
and no arrow under the mouse.

**Make a chain of three**

1. Open the project in the Godot editor.
2. Click **News Flow** at the top.
3. Click **+ New news item**, then **Market news**.
4. Set **Mood** to **Bear**.
5. Set **Move** to **Crash**.
6. Click in the **Headline** box and type `test one`.
7. Click **Create**.
8. Click **+ New news item**, then **Company news**.
9. Set **Move** to **Crash**.
10. Click in the **Text** box and type `test two`.
11. Click **Create**.
12. Click **+ New news item**, then **Company news**.
13. Set **Move** to **Down**.
14. Click in the **Text** box and type `test three`.
15. Click **Create**.
16. Press on the dot at the bottom middle of the `test one` box, drag onto the `test two` box, and let go.
17. Press on the bottom dot of the `test two` box, drag onto the `test three` box, and let go.
18. Click **Arrange**.
19. Check the three boxes run top to bottom, `test one`, `test two`, `test three`, joined by two arrows.
20. Check the details panel on the right has no **Delete news item** button at the bottom.

**Delete takes a box out of its tree**

21. Click the `test two` box.
22. Press **Delete**.
23. Check a window titled **Remove from tree** opens, saying the item stays in its book and naming the ids of `test one` and `test three`.
24. Click **Remove**.
25. Check the `test two` box is gone, both arrows are gone, and `test one` and `test three` are still on the chart with no arrow between them.
26. In the **News items** search box on the left, type `test two`.
27. Check the `test two` item is still listed.
28. Click an empty part of the chart.
29. Press **Ctrl+Z**.
30. Check the `test two` box is back with both its arrows.

**The right-click menu**

31. Right-click the `test three` box.
32. Check a menu opens with **Delete resource** and **Remove from tree**, and the right-hand side now shows `test three`.
33. Click **Remove from tree**.
34. Check a window titled **Remove from tree** opens, naming the id of `test two`.
35. Click **Cancel**.
36. Check nothing changed: three boxes, two arrows.
37. Right-click the `test three` box.
38. Click **Delete resource**.
39. Check a window titled **Delete resource** opens, asking to delete it from its book, naming the id of `test two`, and saying its id is retired.
40. Click **Delete**.
41. Check the `test three` box and its arrow are gone, and the toolbar lists **news_retired_ids.txt** as unsaved.
42. Clear the **News items** search box and type `test three`.
43. Check nothing is listed.

**With no arrows**

44. Right-click the `test two` box.
45. Click **Remove from tree**.
46. Check a window opens: it still has its arrow from `test one`.
47. Click **Remove**.
48. Clear the **News items** search box and type `test two`.
49. Click `test two` in the list.
50. Check its box is on the chart on its own, with no arrows.
51. Click the `test two` box.
52. Press **Delete**.
53. Check its box is gone at once, with no window: it had no arrows.
54. Right-click the `test one` box.
55. Click **Delete resource**.
56. Check a window titled **Delete resource** opens even though `test one` has no arrows now.
57. Click **Delete**.
58. Check the `test one` box is gone.
59. Click an empty part of the chart.
60. Press **Ctrl+Z**.
61. Check the `test one` box is back.

**Put it back**

62. Click **Scene**, then **Quit**. If it asks whether to save the news, click **Don't Save**.
63. In PowerShell, in the project folder, run `git checkout -- src/data/news src/data/news_retired_ids.txt`.
64. Run `Remove-Item src/data/news_chains.cfg -ErrorAction SilentlyContinue`.
65. Run `git status --short src`.
66. Check it prints nothing.

**Report:** any step that did not match, and whether the two menu words read
clearly.

<a id="section-ad"></a>

### AD - Playing StalkleHeads for balance (phase S9) — **open: run as often as wanted**

**This section has no pass or fail.** Phase S9 closed on 2026-11-28; this section
stays, since play is what can reopen a lever. It is how phase S9 of
[stalkleheads-design.md](stalkleheads-design.md) gets what the balance tool cannot
measure: whether reading the tabs feels like it pays, whether a match drags, and
whether each lever in [stalkleheads-tuning.md](stalkleheads-tuning.md) reads well on
screen. The tool plays strategies, not people. Every match played here is evidence
for a decision in that file's agenda.

**Run on a locally exported build of `main`.** No Steam invites and no friends list:
AD2 joins through **JOIN GAME** or the DEV panel, and coming back to a match is
**REJOIN GAME**.

**The play sheet.** After every match, write these down and send them back. A
number is worth more than an impression, but an impression is worth writing too.

- **a.** The date, and the match: how many years, how many people.
- **b.** The plan you played, in a few words ("bought the cheapest P/E", "copied
  the richest desk trader", "held the big dividend payers", "no plan").
- **c.** Your final net worth and your place.
- **d.** The yardstick: everything in BERRY BONDS from year 1 ends a ten-year match
  at about **13,300** and a 25-year match at about **20,500** (starting cash
  10,000). It is no longer one figure: the bond's rate moves with the market
  (decisions.md D389), so nine matches in ten end between 12,100 and 14,800
  at ten years, and between 15,500 and 27,900 at 25. Did you
  beat it?
- **e.** How many years an entry under **SHORT INTEREST** (on the side panel's
  **DESK** page) ended **FLAGGED**, and how many short squeezes started (an entry
  turning **SQUEEZED**).
- **f.** Did a dividend payer (Springfield Nuclear Power, Teamsters Pension Fund,
  Landlords United) ever feel worth holding? Yes, no, or never tried.
- **g.** Any year a price moved and the Company tab's "why the price moved" did not
  explain it to you. Which company, which year.
- **h.** Any moment one column of the board seemed to decide everything.
- **i.** The longest any one year took, roughly, and whether anyone was waiting.
- **j.** If you held a squeezed company: did you sell before **Short squeeze
  over**, and did the end feel readable or like luck?
- **k.** Did a whisper ever change what you bought or sold? Was it right?
- **l.** Anything else that felt wrong, too easy or too random.

#### AD1. One player, ten years

1. Open the folder holding the exported build in File Explorer.
2. Double-click `StalksStalksStalks.exe`.
3. Click **SINGLE PLAYER**.
4. Set **Game** to **StalkleHeads**.
5. Set **Years** to 10.
6. Click **START**.
7. Before trading, pick one plan for the whole match and write it down (sheet line **b**).
8. Make this year's trades on **EXCHANGE**.
9. Click **DESK** on the side panel, and find **SHORT INTEREST**.
10. If any entry ends **FLAGGED**, add one to your count of flagged years (sheet line **e**).
11. If an entry ends **SQUEEZED** for the first time, add one to your count of squeezes (sheet line **e**).
12. Press **Ready for New Year**.
13. Read the news.
14. Click **Close** on the news.
15. Click **COMPANY**.
16. Click **>** until a company whose price moved a lot is shown.
17. Read "why the price moved". If it does not explain the move to you, note the company and the year (sheet line **g**).
18. Repeat steps 8-17 until the final standings show.
19. Write down your final net worth (sheet line **c**).
20. Compare it with about 13,300 (sheet line **d**).
21. Fill in the rest of the sheet.
22. Close the game window.

Play AD1 several times, each time with a different plan. The four plans worth
comparing are the ones the tool measures: cheapest P/E, the earnings trend, copying
the desk's richest trader (shown on the side panel's **DESK**), and the dividend
payers.

#### AD2. A group, ten years

The same match with other people, mainly for sheet lines **h** and **i**. Two or
more machines with their own Steam accounts, or one machine with several copies
through the DEV panel (section P shows how).

1. On the host, start the game.
2. Set **Game** to **StalkleHeads**.
3. Set **Years** to 10.
4. Host an online game.
5. On every other machine, start the game.
6. Click **JOIN GAME**.
7. Pick the host's game from the list.
8. On the host, press **Start**.
9. Note the time.
10. Play the match. Do not tell anyone which plan to play.
11. When the final standings show, note the time again.
12. Ask each player which plan they played, and write it next to their place (sheet line **b**).
13. Ask each player which tabs they used, and which they never opened.
14. Ask whether anyone was bored, and in which part of the year (sheet line **i**).
15. Fill in the rest of the sheet.

#### AD3. A long match (optional)

For the long-match question in [stalkleheads-tuning.md](stalkleheads-tuning.md)
(lever 2): should a long match reward the best reader decisively, or stay close?

1. Play AD1 again with **Years** set to 25.
2. At year 10, write down your net worth and your place.
3. At the end, write down your final net worth and your place.
4. Write one line: did the last fifteen years feel decided, or still open?
5. Compare your final net worth with about 20,500 (sheet line **d**).

<a id="section-ae"></a>

### AE - StalkleHeads whisper tooltips (decisions.md D239) — **passed 2026-11-28**

**Run on 2026-11-28.** Every step passed.

One machine, no Steam. Run on a locally exported build containing D239. To check a
checkout before exporting: the file `src/ui/widgets/whisper_row.gd` contains
`plain_claim`.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year**.
6. Click **Close** on the news.
7. Click **MARKET**.
8. Rest the mouse on the words of the first whisper.
9. Check a tooltip appears naming a company or an industry and saying "much worse than expected", "worse than expected", "will meet expectations", "better than expected" or "much better than expected".
10. Check the tooltip agrees with the whisper's words.
11. Repeat steps 8 to 10 for each other whisper.
12. Click **VIEW HISTORY**.
13. Rest the mouse on a whisper's words in the history.
14. Check the same kind of tooltip appears.
15. Click **COMPANY**.
16. Pick a company that a whisper names, or one in an industry a whisper names.
17. Rest the mouse on the whisper's words under NEWS.
18. Check the same tooltip appears as on the Market tab.
19. If a squeeze whisper is heard in a later year, rest the mouse on it and check the tooltip reads "{company} will be squeezed".
20. Note any wording you want changed, the squeeze and crash lines especially.

<a id="section-af"></a>

### AF - The News Flow tab: filters (news-flow-chart.md §7.1, decisions.md D241) — **passed 2026-11-28**, on the first run

One machine, the **editor**. Needs a checkout whose
`addons/news_flow_chart/core/news_filter.gd` exists. Nothing here changes a
book, so there is nothing to put back.

The **Filter** strip is at the top of the left-hand side of the tab: a **Kind**
dropdown, a **Subject** dropdown, **Mood** and **Move** dropdowns side by side,
an **Include (any)** checkbox and a **Show all on chart** button.

**An industry**

1. Open the project in the Godot editor.
2. Click **News Flow** at the top.
3. Check the **Filter** strip is above **Chains**, reading **All kinds**, **All subjects**, **Any mood** and **Any move**, with **Include (any)** not ticked.
4. Click the **Subject** dropdown.
5. Click **Industry: Consumer Goods (consumer)**.
6. Check the **News items** list holds `mkt_bull_flat_2`, `mkt_bull_up_1`, ids starting `ind_consumer_`, and one id starting `whisp_industry_`, and nothing else.
7. Check the chart did not change.
8. Click **Show all on chart**.
9. Check the chart now holds one box for each item in the **News items** list, and the status line reads **Showing** and that number.

**Include (any)**

10. Tick **Include (any)**.
11. Check the **News items** list grew: it now also holds the industry headlines and industry whispers written for any industry.

**A company**

12. Untick **Include (any)**.
13. Click the **Subject** dropdown.
14. Click **Company: strYker!!! (stryker)**.
15. Check every id in the **News items** list starts `cnews_stryker_`. (No shipped market news or whisper names Stryker yet.)

**Kind, mood and move**

16. Click the **Subject** dropdown.
17. Click **All subjects**.
18. Click the **Kind** dropdown.
19. Click **Market news**.
20. Check every id in the **News items** list starts `mkt_`.
21. Click the **Mood** dropdown.
22. Click **Bear**.
23. Check every id in the list starts `mkt_bear_`.
24. Click the **Move** dropdown.
25. Click **Crash**.
26. Check every id in the list starts `mkt_bear_crash_`.
27. Click the **Kind** dropdown.
28. Click **Company news**.
29. Check the **News items** list is empty: company news has no mood.
30. Click the **Mood** dropdown.
31. Click **Any mood**.
32. Check every id in the list starts `cnews_`, and that clicking one shows **Move** set to **Crash** on the right.

**With the search box**

33. Click in the **News items** search box and type `stryker`.
34. Check exactly two ids are listed, both starting `cnews_stryker_`: Stryker's two Crash items.
35. Clear the search box.
36. Click the **Kind** dropdown.
37. Click **All kinds**.
38. Click the **Move** dropdown.
39. Click **Any move**.
40. Check the **News items** list holds every item again.

**Report:** any step that did not match, and whether any dropdown's words are cut
off at the sidebar's width.

<a id="section-ag"></a>

### AG - The News Flow tab: more than one move or outcome (news-flow-chart.md §7.2, decisions.md D242) — **passed 2026-11-28**, on the first run

One machine, the **editor**. Needs a checkout whose `src/data/market_news.gd`
contains `var moves`. This makes two throwaway items and puts the books back
with git (steps 34-38). **Save any work in open scenes before you start.**

**A shipped item, converted**

1. Open the project in the Godot editor.
2. Click **News Flow** at the top.
3. In the **News items** search box on the left, type `mkt_bull_flat_1`.
4. Click `mkt_bull_flat_1` in the list.
5. Click its box on the chart.
6. Check the right-hand side shows **Moves** as a row of five checkboxes, **Crash**, **Down**, **Flat**, **Up** and **Surge**, with only **Flat** ticked.
7. Check the box on the chart reads `Mood: Bull  ·  Move: Flat`.
8. Check the toolbar's status line shows nothing as unsaved.

**A new item with two moves**

9. Click **+ New news item**, then **Market news**.
10. Set **Mood** to **Bear**.
11. Tick **Crash**.
12. Tick **Down**.
13. Click in the **Headline** box and type `test one`.
14. Click **Create**.
15. Check the status line reads **Created mkt_bear_crash_down_1.**
16. Check the new box reads `Mood: Bear  ·  Move: Crash, Down`.
17. Untick **Down** on the right-hand side.
18. Check the box now reads `Mood: Bear  ·  Move: Crash`, and its id is still `mkt_bear_crash_down_1`.
19. Tick **Down** again.

**A whisper with two outcomes**

20. Click **+ New news item**, then **Whisper**.
21. Check **Outcomes** is a row of five checkboxes, **Much worse** to **Much better**, none ticked.
22. Tick **Much worse**.
23. Tick **Worse**.
24. Click in the **Text** box and type `test two`.
25. Click **Create**.
26. Check the status line reads **Created whisp_company_much_worse_worse_1.**

**The Move filter**

27. Click the **Move** dropdown in the **Filter** strip.
28. Click **Down**.
29. Check `mkt_bear_crash_down_1` is in the **News items** list.
30. Click the **Move** dropdown.
31. Click **Flat**.
32. Check `mkt_bear_crash_down_1` is not in the list.
33. Click **Save** in the toolbar, then check **Problems: none** at the bottom.

**Put it back**

34. Click **Scene**, then **Quit**.
35. In PowerShell, in the project folder, run `git checkout -- src/data/news src/data/news_retired_ids.txt`.
36. Run `Remove-Item src/data/news_chains.cfg -ErrorAction SilentlyContinue`.
37. Run `git status --short src`.
38. Check it prints nothing.

**Report:** any step that did not match, and whether the checkboxes fit across
the right-hand side.

<a id="section-ah"></a>

### AH - The News Flow tab: any company of one industry (news-flow-chart.md §7.3, decisions.md D243) — **passed 2026-11-28**, on the first run

One machine, the **editor**. Needs a checkout whose `src/data/company_news.gd`
contains `industry_id`. This makes two throwaway items and puts the books back
with git (steps 29-33). **Save any work in open scenes before you start.**

**Company news for any Energy company**

1. Open the project in the Godot editor.
2. Click **News Flow** at the top.
3. Click **+ New news item**, then **Company news**.
4. On the right-hand side, click the **Company** dropdown.
5. Check it lists **(any)**, then one **Any … company** entry per industry, then the companies.
6. Click **Any Energy company (energy)**.
7. Check the right-hand side shows no separate **Industry Id** field.
8. Tick **Up**.
9. Click in the **Headline** box and type `test one`.
10. Click **Create**.
11. Check the status line reads **Created cnews_in_energy_up_1.**
12. Check the status line lists `energy.tres` as unsaved.
13. Check the new box reads `Company: (any)  ·  Industry: energy  ·  Move: Up`.
14. Click the **Company** dropdown on the right-hand side.
15. Click **(any)**.
16. Check the box reads `Company: (any)  ·  Move: Up`.
17. Press **Ctrl+Z**.
18. Check the box reads `Company: (any)  ·  Industry: energy  ·  Move: Up` again.

**A whisper for any Energy company**

19. Click **+ New news item**, then **Whisper**.
20. Tick **Worse**.
21. Click in the **Text** box and type `test two`.
22. Click **Create**.
23. Click the new box on the chart.
24. On the right-hand side, click the **Subject** dropdown.
25. Click **Any Energy company (energy)**.

**The Subject filter**

26. Click the **Subject** dropdown in the **Filter** strip.
27. Click **Industry: Energy (energy)**.
28. Check both new items are in the **News items** list.

**Put it back**

29. Click **Scene**, then **Quit**, and click **Don't Save** if asked.
30. In PowerShell, in the project folder, run `git checkout -- src/data/news src/data/news_retired_ids.txt`.
31. Run `Remove-Item src/data/news_chains.cfg -ErrorAction SilentlyContinue`.
32. Run `git status --short src`.
33. Check it prints nothing.

**Report:** any step that did not match.

<a id="section-ai"></a>

### AI - The News Flow tab: same-year links (news-flow-chart.md §7.4, decisions.md D244) — **passed 2026-11-28**, on the first run

One machine, the **editor**. Needs a checkout whose `src/sim/same_year_rules.gd`
exists. This changes shipped items and puts the books back with git (steps
33-37). **Save any work in open scenes before you start.**

A same-year arrow runs **sideways**, in **light blue**, from the right-hand dot
of the item required to the left-hand dot of the one that requires it. Each box
has these two side dots beside its conditions line, as well as its top and
bottom dots.

**Through the details panel**

1. Open the project in the Godot editor.
2. Click **News Flow** at the top.
3. In the **News items** search box on the left, type `cnews_any_flat_1`.
4. Click `cnews_any_flat_1` in the list.
5. Click its box on the chart.
6. Check the box has a light blue dot on its left edge and one on its right edge, level with its conditions line.
7. On the right-hand side, find **Requires Same Year** and click its dropdown, **Add one required in the same year...**.
8. Check the list holds market news and industry headlines only: no company news, whispers or chatter.
9. Click `mkt_bull_flat_1`.
10. Check a `mkt_bull_flat_1` box appears, in the same row as `cnews_any_flat_1` and to its left.
11. Check a light blue arrow runs from the right dot of `mkt_bull_flat_1` to the left dot of `cnews_any_flat_1`, with its head on the left dot.
12. Check **Requires Same Year** on the right now lists `mkt_bull_flat_1` with a **Remove** button.
13. Click **Save** in the toolbar.
14. Check the **Problems** strip at the bottom names `cnews_any_flat_1`: it names no subject, and `mkt_bull_flat_1` names none for it.
15. Press **Ctrl+Z**.
16. Check the light blue arrow is gone.

**Drawing one with the mouse**

17. In the search box, type `ind_consumer_down_1`.
18. Drag `ind_consumer_down_1` from the **News items** list onto an empty part of the chart, and let go.
19. Press on the right-hand dot of the `mkt_bull_flat_1` box, drag to the left-hand dot of the `ind_consumer_down_1` box, and let go.
20. Check a light blue arrow now runs between them.
21. Click the `ind_consumer_down_1` box.
22. Check **Requires Same Year** on the right lists `mkt_bull_flat_1`.
23. Click **Arrange** in the toolbar.
24. Check `ind_consumer_down_1` is in the same row as `mkt_bull_flat_1`, to its right.

**Refused, with the reason**

25. Press on the right-hand dot of the `ind_consumer_down_1` box, drag to the left-hand dot of the `mkt_bull_flat_1` box, and let go.
26. Check no new arrow appears, and the status line says market news cannot require anything in the same year.
27. Press on the right-hand dot of the `mkt_bull_flat_1` box, drag to the **top** dot of the `ind_consumer_down_1` box, and let go.
28. Check no white arrow appears: a side dot joins only a side dot.

**Deleting one**

29. Click on the light blue arrow, away from both boxes.
30. Check it changes color, so it is selected.
31. Press **Delete**.
32. Check the arrow is gone and both boxes stay.

**Put it back**

33. Click **Scene**, then **Quit**, and click **Don't Save** if asked.
34. In PowerShell, in the project folder, run `git checkout -- src/data/news src/data/news_retired_ids.txt`.
35. Run `Remove-Item src/data/news_chains.cfg -ErrorAction SilentlyContinue`.
36. Run `git status --short src`.
37. Check it prints nothing.

**Report:** any step that did not match, and whether the side dots are easy to
hit with the mouse.

<a id="section-aj"></a>

### AJ - StalkleHeads shared and personal whispers (design §8.5, decisions.md D245-D247) — **passed 2026-11-28**, on the first run

**Run on 2026-11-28.** Every step passed. Also checked beyond the steps: the host
quit the match, rejoined it, and heard its old whispers again.

Run on locally exported builds containing W1. To check a checkout before exporting:
the file `src/sim/news_selector.gd` contains `personal_whispers_for`.

Each round, every player hears **one shared whisper**, the same for everyone, and
**one personal whisper** nobody else hears, plus a squeeze or crash whisper when
there is one. **Nothing on screen says which is which**, and the personal whisper
is sometimes listed first and sometimes second. AJ1 needs one machine; AJ2 to AJ5
need two machines and two Steam accounts. Call the machines **A** and **B**. A
hosts.

#### AJ1. One player hears two

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year**.
6. Click **Close** on the news.
7. Click **MARKET**.
8. Check there are two whispers under the whispers heading, or three if one is about a squeeze.
9. Check nothing beside any whisper says it is shared or personal.
10. Quit to the title screen.

#### AJ2. Two players: one in common, one each

11. On A, set **Game** to **StalkleHeads**, then host an online game.
12. On B, join it from **JOIN GAME**.
13. On A, press **Start**.
14. On both machines, press Ready.
15. On both machines, click **Close** on the news.
16. On both machines, click **MARKET**.
17. On A, write down each whisper: its source and its words, top to bottom.
18. On B, write down each whisper the same way.
19. Check exactly one ordinary whisper is on both lists, with the same source and words.
20. If a squeeze or crash whisper is heard, check it is on both lists too.
21. Check each machine has one more ordinary whisper that is not on the other's list.
22. Check nothing on either machine marks which whisper is shared.
23. Repeat steps 14 to 22 three more times, writing down each year's whispers.
24. Check that on at least one machine the shared whisper was listed above the other whisper in some year and below it in another.

#### AJ3. The history shows only your own

25. On A, click **VIEW HISTORY**.
26. Check every round shows the shared whisper and A's own whisper, as written down in AJ2.
27. Check no round shows a whisper that only B wrote down.
28. On A, click **CLOSE**.
29. On B, click **VIEW HISTORY**.
30. Check every round shows the shared whisper and B's own whisper, as written down in AJ2.
31. Check no round shows a whisper that only A wrote down.
32. On B, click **CLOSE**.

#### AJ4. The Company tab

33. On A, click **COMPANY**.
34. Pick the company A's own whisper this year names, or a company in the industry it names.
35. Check A's own whisper is listed under NEWS.
36. On B, click **COMPANY**.
37. Pick the same company.
38. Check A's own whisper is not listed on B, unless B wrote down the same words from the same source.

#### AJ5. Rejoining and taking over keep the same whispers

39. On B, press Escape, then **Leave Game**, then confirm.
40. On B, press **REJOIN GAME**.
41. Check B lands on the playing screen on the same year as A.
42. On B, click **MARKET**.
43. Check B's whispers are the ones B wrote down for this year.
44. On B, click **VIEW HISTORY**.
45. Check every round matches what B wrote down.
46. On B, click **CLOSE**.
47. On A, press Escape, then **Leave Game**, then confirm.
48. Check B carries on as the host.
49. On B, click **MARKET**.
50. Check B's whispers are still the ones B wrote down for this year.
51. On B, press Ready.
52. Check B hears two new whispers, or three with a squeeze whisper.

**Report:** any step that did not match, and whether it was easy to tell from the
whispers alone who might know what.

<a id="section-ak"></a>

### AK - StalkleHeads whispers about how next year moves (design §8.6, decisions.md D249) — **passed 2026-11-28**, on the first run

One machine, no Steam. Run on a locally exported build containing D249. To check a
checkout before exporting: the file `src/sim/whisper_rules.gd` contains
`company_change_percent`.

A whisper now says whether a company's **value** (its price before market news,
trading and squeezes) or an industry's **year** will fall sharply, fall, hold, rise
or rise sharply. It no longer says "better than expected".

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year**.
6. Click **Close** on the news.
7. Click **MARKET**.
8. Rest the mouse on the words of the first whisper.
9. Check the tooltip reads "{name} will fall sharply", "will fall", "will hold steady", "will rise" or "will rise sharply".
10. Check no tooltip says "expected".
11. Write down each whisper's subject, source and tooltip.
12. Press **Ready for New Year**.
13. Click **Close** on the news.
14. Click **MARKET**.
15. Click **VIEW HISTORY**.
16. Find the round headed with the year you just played.
17. Check each of its whispers shows an outcome like "Outcome: rose sharply (+24%)", with a band and a percent.
18. For a company whisper from step 11, click **COMPANY** and pick that company.
19. Check the price moved the same way as the outcome's percent, up or down. Market news, trading or a squeeze can make it differ now and then; note it if it does.
20. For an industry whisper from step 11, click **INDUSTRIES**.
21. Check the first percent on that industry's row matches the outcome's percent.
22. Repeat steps 12 to 21 for four more years.
23. Check that whenever a Rock Solid whisper said rise or rise sharply, the outcome rose or held, and never fell sharply.
24. Note any whisper wording you want changed. The five company lines you wrote still mention expectations: "should just barely meet expectations" and "Better than expected".

**Report:** any step that did not match, and how often in step 19 the price went the
other way.

<a id="section-al"></a>

### AL - StalkleHeads named sources and their reputation (design §8.7, decisions.md D250, D251) — **withdrawn** (reversed by D252 before it was run)

One machine, no Steam. Run on a locally exported build containing D251. To check a
checkout before exporting: the file `src/sim/whisper_reputation.gd` contains
`word_for`.

A whisper's source is now a name, with one word under it: the reputation that
source has earned with you. Everyone starts at Hit-or-miss; it goes up when one of
its whispers comes true and down when one does not.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year**.
6. Click **Close** on the news.
7. Click **MARKET**.
8. Check each whisper's source shows a name such as "SOURCE NAME 3" and under it "Hit-or-miss".
9. If a squeeze or crash whisper is shown, check its source shows "Questionable" alone.
10. Rest the mouse on a source's name.
11. Check the tooltip explains the word is the reputation it has earned with you.
12. Write down each whisper's source name and what it said.
13. Press **Ready for New Year**.
14. Click **Close** on the news.
15. Click **MARKET**.
16. Click **VIEW HISTORY**.
17. Check each whisper of the year you wrote down ends with "Came true." or "Wrong.".
18. Check "Came true." appears only when the outcome went the way the whisper said: rise or fall. No whisper says it will hold steady (D364); one about a year that held steady is "Wrong.".
19. Click **CLOSE**.
20. Repeat steps 12 to 19 for eight more years.
21. Check that a source whose whispers came true twice more than they were wrong now shows "Credible".
22. Check that a source wrong twice more than right shows "Questionable".
23. Note whether the words helped you decide which whispers to believe.

**Report:** any step that did not match; anything in step 23.

<a id="section-am"></a>

### AM - StalkleHeads source names (decisions.md D252) — **passed 2026-11-29**, on the first run

One machine, no Steam. Run on a locally exported build containing D252. To check a
checkout before exporting: the file `src/sim/whisper_rules.gd` contains
`PLACEHOLDER_NAMES`.

Each whisper source now has a name, shown above its rating in brackets. Each rating is always
the same person.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year**.
6. Click **Close** on the news.
7. Click **MARKET**.
8. Check each whisper's source shows a name such as "B. Whisper" on one line and its rating under it in brackets, such as "(CREDIBLE)".
9. Check a dark green line separates each whisper from the next.
10. Check the names match the ratings: A. Whisper is (ROCK SOLID), B. Whisper (CREDIBLE), C. Whisper (HIT-OR-MISS), D. Whisper (QUESTIONABLE), E. Whisper (GOSSIP).
11. If a squeeze or crash whisper is shown, check it shows D. Whisper and (QUESTIONABLE).
12. Click **VIEW HISTORY**.
13. Check each whisper there shows the same name and rating.
14. Check a dark green line separates each whisper from the next within a year, and a bright green line separates one year from the next.
15. Check each settled outcome reads like "Outcome: rose sharply (+24%)", with no "Came true" or "Wrong".
16. Click **CLOSE**.
17. Play three more years, pressing **Ready for New Year** and closing the news each time.
18. Check the same name always goes with the same rating.

**Report:** any step that did not match.

<a id="section-an"></a>

### AN - StalkleHeads dividers and the Industries news scroll (decisions.md D254) — **passed 2026-11-29**, on the first run

One machine, no Steam. Run on a locally exported build containing D254. To check a
checkout before exporting: the file `src/ui/dividers.gd` exists.

Bright green lines now divide the sections of each tab and dark green lines the
items of a list. On INDUSTRIES only the news column scrolls.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year**.
6. Click **Close** on the news.
7. Press **Ready for New Year** again, and click **Close** on the news. Repeat until the top bar reads Year 4.
8. On **EXCHANGE**, click **DESK** at the top right.
9. Check a bright green line sits between the strategy list and **SHORT INTEREST**.
10. Check a bright green line sits above **CHATTER**.
11. Scroll the panel down with the mouse wheel.
12. Check a dark green line separates each trader's chatter from the next.
13. Click **MARKET**.
14. Check a bright green line sits between the market's figures and **INDEX, BY YEAR**.
15. Click **INDUSTRIES**.
16. Check a bright green line sits between the industry table and the chart below it.
17. Check a dark green line sits above **FROM THE HEADLINES** and above **INDUSTRY REPORT**.
18. Put the mouse over the column under **WITHIN THE INDUSTRY** and scroll down with the mouse wheel.
19. Check only that column moved: the table at the top and the chart on the left stayed still.
20. If that column had nothing to scroll, check it shows no scroll bar.
21. Click another industry in the table.
22. Check its column starts at the top, with **WITHIN THE INDUSTRY** showing.
23. Click **COMPANY**.
24. Check a bright green line sits under the line with **COMPANIES**, **<** and **>**.
25. Check a bright green line sits under the company's description.
26. Scroll down with the mouse wheel.
27. Check a bright green line sits under the earnings yield line, and another under **NEWS** if the company has news.
28. Click **>** until **NPC ACTIVITY, LAST YEAR** lists two or more traders.
29. Check a dark green line separates each trader, with its chatter, from the next.

**Report:** any step that did not match, and any tab where a line looks out of place.

<a id="section-ao"></a>

### AO - StalkleHeads trader names and what their chatter names (decisions.md D255) — **passed 2026-11-29**, on the first run

One machine, no Steam. Run on a locally exported build containing D255. To check a
checkout before exporting: `src/data/traders/value_1.tres` has
`display_name = "A. Value"`.

Traders are named by a letter and their desk role until the owner names them,
and are shown with the role in brackets. Their chatter says what they traded, by
ticker.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year**.
6. Click **Close** on the news.
7. On **EXCHANGE**, click **DESK** at the top right.
8. Scroll the panel down to **CHATTER**.
9. Check each trader is named like **A. Value (Value)**: a letter, a full stop, its role, then the role again in brackets.
10. Check the line under each name starts **Bought**, **Sold**, **Shorted**, **Covered** or **Held**, and does not start **NPC CHATTER:**.
11. Check every line starting **Bought** is followed by one or more tickers, separated by commas.
12. Check a **C. Short (Short)** line, if shown, starts **Shorted**, **Covered** or **Held**, never **Bought**.
13. Click **COMPANY**.
14. Click **>** until **NPC ACTIVITY, LAST YEAR** lists a trader.
15. Check the **TRADER** column names it the same way, such as **B. Growth (Growth)**.
16. If the row's **LAST YEAR** says **Bought**, check the fainter line under it reads **Bought** and this company's ticker.

**Report:** any step that did not match, and any name or line that is cut off.

<a id="section-ap"></a>

### AP - StalkleHeads chatter for a trader that switched stalks (decisions.md D258) — **passed 2026-11-29**, on the second run: the first build would not start because of a stale export cache (D257)

One machine, no Steam. Run on a locally exported build containing D258. To check a
checkout before exporting: `src/data/traders/value_1.tres` has a
`chatter_switched` line.

When a trader's pick changes it sells its old stalk and buys the new one. Its
chatter now names both instead of only the buy.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year**.
6. Click **Close** on the news.
7. Press **Ready for New Year**.
8. Click **Close** on the news.
9. Press **Ready for New Year**.
10. Click **Close** on the news.
11. On **EXCHANGE**, click **DESK** at the top right.
12. Scroll the panel down to **CHATTER**.
13. Check at least one line reads **Sold**, a ticker, then **, bought** and a different ticker.
14. Check no line reads **Bought** and then also names a sale.
15. Check a **Short** trader's line, if it names two tickers, reads **Covered** one ticker **, shorted** another.
16. If step 13 found no such line, press **Ready for New Year**, click **Close**, and check again, up to year 6.

**Report:** any step that did not match, and the year you reached if step 16 never found a switch.

<a id="section-aq"></a>

### AQ - StalkleHeads: messaging the desk traders (decisions.md D260, D261) — **passed 2026-11-29**, on the first run

One machine, no Steam. Run on a locally exported build containing D261. To check a
checkout before exporting: `src/ui/screens/stalkleheads/messages_tab.gd` has a
line `const DESK_CAPTION`.

Each trader answers with a placeholder that names what it understood, such as
`GREETING (VALUE): placeholder`. The owner writes the real replies later.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **Close** on the news, if it is open.
6. Click **MESSAGES**.
7. Check the list on the right shows **PLAYERS** and your name, then a heading **DESK**, then the traders: **A. Contrarian**, **B. Contrarian**, **C. Contrarian**, **A. Growth** and so on.
8. Scroll the list down with the mouse wheel.
9. Check it ends with **C. Value**.
10. Click **A. Value**.
11. Check the chat's header reads **Chat with A. Value (Value)**.
12. Check there is no **BLOCK** button at the top of the chat.
13. Click the box at the bottom of the chat.
14. Type `hi` and press Enter.
15. Check the chat shows **You: hi**, then **A. Value: GREETING (VALUE): placeholder**.
16. Type `what is your strategy` and press Enter.
17. Check the reply starts **A. Value: STRATEGY (VALUE)**.
18. Type `what did you do` and press Enter.
19. Check the reply starts **A. Value: LAST MOVE (VALUE, held)**: no year has been played yet.
20. Type `what do you own` and press Enter.
21. Check the reply starts **A. Value: HOLDINGS (VALUE, holds none)**.
22. Type `is it a bull market` and press Enter.
23. Check the reply starts **A. Value: MARKET (VALUE, bull)**.
24. Type `any tips` and press Enter.
25. Check the reply starts **A. Value: TIP (VALUE)** or **A. Value: STRATEGY (VALUE)**.
26. Type `what about my trades` and press Enter.
27. Check the reply starts **A. Value: MY TRADES (VALUE, no trades)**.
28. Type `bye` and press Enter.
29. Check the reply starts **A. Value: SIGN OFF (VALUE)**.
30. Type `zqxjv` and press Enter.
31. Check the reply starts **A. Value: NOT UNDERSTOOD (VALUE)**.
32. Click **EXCHANGE**.
33. Press **Ready for New Year**.
34. Click **Close** on the news.
35. Buy 1 share of any company.
36. Click **MESSAGES**.
37. Click **A. Value**.
38. Type `what about my trades` and press Enter.
39. Check the reply starts **A. Value: MY TRADES (VALUE, agrees)** or **A. Value: MY TRADES (VALUE, disagrees)**, not **no trades**.
40. Type `what did you do` and press Enter.
41. Check the reply starts **A. Value: LAST MOVE (VALUE,** followed by **bought**, **sold** or **held**.
42. Type the ticker of any company on the board, as shown on **EXCHANGE**, and press Enter.
43. Check the reply starts **A. Value: COMPANY (VALUE,** followed by **likes**, **neutral** or **dislikes**.
44. Click **B. Short** in the list.
45. Type `who are you` and press Enter.
46. Check the reply reads **B. Short: WHO ARE YOU (SHORT): placeholder**.

**Report:** any step that did not match, and any trader name or reply that is cut off.

<a id="section-ar"></a>

### AR - StalkleHeads: a desk trader types its reply; off-topic words (decisions.md D262) — **passed 2026-11-29**

One machine, no Steam. Run on a locally exported build containing D262. To check a
checkout before exporting: `src/ui/screens/main/main.gd` has a line
`const TRADER_TYPING_MAX_SEC`.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **Close** on the news, if it is open.
6. Click **MESSAGES**.
7. Click **A. Value** under **DESK**.
8. Click the box at the bottom of the chat.
9. Type `hi` and press Enter.
10. Check that **A. Value.** appears under the chat, above the box, with its dots going from one to three and back.
11. Check that after a second or two the dots disappear and the reply **A. Value: GREETING (VALUE): placeholder** appears.
12. Type `what is the weather like` and press Enter.
13. Wait for the dots to disappear.
14. Check the reply starts **A. Value: OFF TOPIC (VALUE)**.
15. Type `hi` and press Enter, then at once type `bye` and press Enter.
16. Check the dots stay until both replies are in, the last starting **A. Value: SIGN OFF (VALUE)**.
17. Type `hi` and press Enter, then at once click **B. Short** in the list.
18. Click **A. Value** in the list.
19. Check its reply to that last `hi` is there, and no dots are showing.

**Report:** any step that did not match, and whether the pause feels too short or too long.

<a id="section-as"></a>

### AS - StalkleHeads: suggested messages in a trader's chat (decisions.md D263) — **passed 2026-11-29**

One machine, no Steam. Run on a locally exported build containing D263. To check a
checkout before exporting: `src/sim/npc_chat_suggestions.gd` exists.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **Close** on the news, if it is open.
6. Click **MESSAGES**.
7. Click **A. Value** under **DESK**.
8. Check the box at the bottom reads **Type here, or /? for ideas**, and a **?** button sits beside **SEND**.
9. Click **?**.
10. Check a list opens above the box, as gray-green text, the same color as the box's hint, on the dark box color, not as buttons: **hi**, **who are you**, **what is your strategy**, **what trades did you make**, **what do you own**, **what do you think of** followed by a ticker, **how is the market**, **any tips**, **what do you think of my trades**, **bye**.
11. Click **what do you own**.
12. Check the list closes, the box reads **what do you own**, and nothing was sent.
13. Press Enter.
14. Check the reply starts **A. Value: HOLDINGS (VALUE**.
15. Click the box, type `/?`.
16. Check the list opens with **hi** lit.
17. Press the Down arrow twice.
18. Check **what is your strategy** is lit.
19. Press Enter.
20. Check the box reads **what is your strategy** and nothing was sent.
21. Press Enter.
22. Check the reply starts **A. Value: STRATEGY (VALUE)**.
23. Type `/?`, then press Escape.
24. Check the list closes and the box is empty.
25. Click **?**, then click **?** again.
26. Check the list opens, then closes.
27. Click **Ann** under **PLAYERS**, if there is one; otherwise click **You**.
28. Check that chat has no **?** button, and typing `/?` opens no list.

**Report:** any step that did not match, and any suggestion that got the wrong kind of reply.

<a id="section-at"></a>

### AT - StalkleHeads: Company charts grow rightward (decisions.md D264) — **passed 2026-11-29**, on the first run

One machine, no Steam. Run on a locally exported build containing D264. To check a
checkout before exporting: the file `src/ui/screens/stalkleheads/company_tab.gd`
contains `CHART_YEARS_AT_MOST`.

Each year on the Company tab's charts is now as wide as it would be with the whole
match drawn, so the charts start narrow on the left and grow rightward.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Set **Years** to **10**.
5. Click **START**.
6. Press **Ready for New Year**.
7. Click **Close** on the news.
8. Click **COMPANY**.
9. Scroll down until the chart buttons show.
10. Click **SALES**.
11. Check the two years of bars sit at the left, taking about a fifth of the chart, with empty space to the right.
12. Check the line along the bottom of the chart stops just after the last year's bars.
13. Check the line along the bottom of the chart is level with the line under **Total** in WHY THE PRICE MOVED.
14. Click **PRICE**, **MARGIN**, **PER SHARE** and **P/E** in turn.
15. Check each one also sits at the left rather than filling the width.
16. Click **SALES**.
17. Press **Ready for New Year**, then click **Close** on the news. Repeat until the top bar reads Year 5.
18. Check the bars are the same width as in step 11 and the chart has grown rightward.
19. Press **Escape**.
20. Click **LEAVE TO TITLE SCREEN**.
21. Confirm leaving.
22. Click **SINGLE PLAYER**.
23. Set **Game** to **StalkleHeads**.
24. Set **Years** to **40**.
25. Click **START**.
26. Press **Ready for New Year**.
27. Click **Close** on the news.
28. Click **COMPANY**.
29. Scroll down until the chart buttons show.
30. Click **SALES**.
31. Check the two years of bars are narrower than in step 11 but still easy to see.

**Report:** any step that did not match, and any chart that still looks stretched.

<a id="section-au"></a>

### AU - StalkleHeads: trading on margin (margin-trading-study.md M4, decisions.md D265-D270, D273, D274) — **passed 2026-11-30; re-run in full after D274 (wipe-out question and report, REPAY on HOLDINGS) passed 2026-11-30**

One machine, no Steam. Run on a locally exported build containing M4. To check a
checkout before exporting: `src/ui/widgets/loan_panel.gd` has a function
`_refresh_margin`.

A margin call cannot be arranged by hand in a few steps; the call, READY's question
in a call, READY's wipe-out warning below 40% (its wording and red words), the
dialog's colors in every band, YOU WERE WIPED OUT and the forced sale are covered by
`tests/unit/test_margin_screen.gd`.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Check the **Margin** row's box reads **Enable Margin Accounts** and is ticked.
5. Click **START**.
6. Click **Close** on the news, if it is open.
7. Check the button at the bottom left reads **MARGIN**.
8. Check **HOLDINGS** on the right shows **CASH**, **NET** and **BUYING POWER**, and no **MARGIN OWED**.
9. Check **BUYING POWER** is one and a half times **CASH**.
10. Click **Ready for New Year**.
11. Click **Close** on the news.
12. Click **MARGIN**.
13. Check the dialog's title reads **Margin Account**.
14. Check the terms end with a sentence on being wiped out, ending **One bad year can do this without a margin call first.**
15. Check the **Buy on margin** box is not ticked.
16. Hover over **Buy on margin**.
17. Check its tooltip is a narrow box beside the pointer, with **Off:** starting a new line.
18. Check the dialog's lower half is split in two: a list of figures on the left, and **Buy on margin** with **BORROW** on the right.
19. Check the list reads, one to a row: **Owed**, **Equity**, **Stalks**, **Equity %**, **Buying power**, **Borrowing max**, **Fall to before margin call**, **Fall to before wipe-out**.
20. Check **Owed** reads **$0** and the **Equity %** figure is green.
21. Check both **Fall to** rows read **--**.
22. Check there is a **BORROW** section and no **REPAY** section.
23. Click **Close**.
24. On **EXCHANGE**, pick the company with the highest **PRICE**.
25. Hover over its quantity box and note the number in the tooltip **Most you can afford**.
26. Type that number plus one into its quantity box.
27. Check its **BUY** button is grayed.
28. Hover over that **BUY** button.
29. Check its tooltip starts **This BUY costs** and ends **Tick the "Buy on margin" option in the MARGIN menu to enable buying on margin.**
30. Click **MARGIN**.
31. Tick **Buy on margin**.
32. Click **Close**.
33. Check the same **BUY** button is no longer grayed.
34. Click **BUY**.
35. Check a question appears starting **This buy costs**, naming how much you will need to borrow on margin at **8%** interest per year, and ending **to complete this purchase.**
36. Check it has an unticked **Don't show again** box and the buttons **Go back** and **Buy on margin**.
37. Click **Go back**.
38. Check the company's **HELD** is still **0** and **HOLDINGS** shows no **MARGIN OWED**.
39. Click **BUY** again.
40. Tick **Don't show again**.
41. Click **Buy on margin**.
42. Check the company's **HELD** is the number you typed.
43. Check **HOLDINGS** now shows **MARGIN OWED** in red, and **EQUITY %** under **BUYING POWER**.
44. Check the line under the **MARGIN** button reads **Int.** and an amount.
45. Check the same company's quantity box shows a number in a grayed red, where cash alone no longer buys a share.
46. Hover over that quantity box.
47. Check the tooltip reads **Most you can afford on margin:** and that number.
48. Type `1` into the same quantity box.
49. Click **BUY**.
50. Check no question appears and **HELD** goes up by one.
51. Click **MARGIN**.
52. Check **Owed** in the list matches **MARGIN OWED**.
53. Check **Equity %** in the list matches **EQUITY %** under **BUYING POWER**.
54. Check **Equity %** is green at 55% or more, yellow from 40% to 54%, red below 40%.
55. Check both **Fall to** rows show an amount, then a fall in percent in brackets, such as **(-50%)**.
56. Check each **Fall to** row is green for a fall of 40% or more, yellow from 20% to 39%, red below 20%.
57. Check the **REPAY** row reads, left to right, an amount box, **Repay Max** and **Repay**, lined up under the **BORROW** row's box, **Max** and **Borrow**.
58. Click **Repay Max**.
59. Check the box under **REPAY** now holds your **CASH**, the **Repay** button is highlighted, and **MARGIN OWED** has not changed.
60. Clear the box under **REPAY**.
61. Type `100` into the box under **REPAY**.
62. Click **Repay**.
63. Check the dialog closes and the message line reads **Repaid.** and how much is still owed on margin.
64. Check **HOLDINGS** shows a **REPAY** line under **EQUITY %**, with a grayed number in its box and a grayed **PAY**.
65. Check the grayed number is your **CASH**, or **MARGIN OWED** if that is less.
66. Type your **CASH** plus one into the box beside **REPAY**.
67. Check the box turns red and **PAY** stays grayed.
68. Hover over **PAY**.
69. Check its tooltip says the repayment is more than your cash.
70. Clear the box beside **REPAY**.
71. Type `50` into the box beside **REPAY**.
72. Click **PAY**.
73. Check the box empties, the message line reads **Repaid.** and how much is still owed, and **MARGIN OWED** went down by 50.
74. Click **Ready for New Year**.
75. Check the news shows a section **YOUR MARGIN ACCOUNT** with a **Margin owed** line and an **Equity at year end** line.
76. Turn the mouse scroll wheel over the news.
77. Check the news is still open and nothing behind it moved.
78. Click **Close** on the news.
79. Check the line beside the **MARGIN** button names **Margin interest** and an amount.
80. Press **Esc**.
81. Click **SETTINGS** on the pause menu.
82. Check **Margin** shows **Ask before a buy borrows on margin**, not ticked.
83. Tick it.
84. Click **BACK**.
85. Click **BACK TO THE GAME**.
86. Click **MARGIN**.
87. Check **Buy on margin** is still ticked.
88. Click **Close**.
89. Type the grayed red number shown in the highest-priced company's box into that box.
90. Click **BUY**.
91. Check the question appears again.
92. Click **Go back**.
93. Press **Esc**.
94. Click **LEAVE TO TITLE SCREEN**, and confirm if asked.
95. Click **SINGLE PLAYER**.
96. Set **Game** to **StalkleHeads**.
97. Click **START**.
98. Click **Close** on the news, if it is open.
99. Click **Ready for New Year**.
100. Click **Close** on the news.
101. Click **MARGIN**.
102. Check **Buy on margin** is not ticked: it starts off in every game.

**Report:** any step that did not match, and any line that is cut off or runs off its box.

<a id="section-av"></a>

### AV - StalkleHeads: the bar over a chat (decisions.md D275) — **passed 2026-11-30**, on the first run

One machine, no Steam. Run on a locally exported build containing D275. To check a
checkout before exporting: `src/ui/widgets/chat_heading.gd` exists.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **Close** on the news, if it is open.
6. Click **MESSAGES**.
7. Click **You** under **PLAYERS**.
8. Check the top of the chat shows a small square with a bright green border holding the first letter of your name, then **Notes - only you see these**.
9. Check the square is about as tall as one line of text, and the bar is no taller than the square.
10. Click **A. Value** under **DESK**.
11. Check that chat's bar shows a square with **A**, then **A. Value**, then **Value** in fainter text at the right, and no **BLOCK** button.
12. Check the two chats sit side by side and both bars line up.
13. Click **B. Contrarian** under **DESK**.
14. Check it replaces your notes, not **A. Value**, and its bar reads **B. Contrarian** with **Contrarian** in fainter text.
15. Check no bar anywhere says **Chat with**.

**Report:** any step that did not match, and a screenshot of the bars if anything looks off: a letter not centered, the border clipped, or the bar taller than the square.

<a id="section-aw"></a>

### AW - StalkleHeads: the dark box around a chat's messages (decisions.md D276) — **passed 2026-12-01**

One machine, no Steam. Run on a locally exported build containing D276. To check a
checkout before exporting: `src/ui/widgets/chat_panel.tscn` contains `MessageBox`.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **Close** on the news, if it is open.
6. Click **MESSAGES**.
7. Click **A. Value** under **DESK**.
8. Check the area between the bar at the top and the type box at the bottom is a darker box with a thin gray-green border.
9. Type `hi` and press Enter.
10. Check both lines, yours and the reply, are inside the dark box.
11. Click **B. Value** under **DESK**.
12. Check both chats have their own dark box, the same height, side by side.
13. Click **?** in the **A. Value** chat.
14. Check the list of suggestions opens under the dark box, and the box gets shorter rather than being covered.
15. Click **?** again.
16. Type `hi` and press Enter nine more times, waiting for each reply.
17. Check the box scrolls, its scroll bar is inside the border, and the newest line is at the bottom.

**Report:** any step that did not match, and a screenshot if the box or its border looks wrong.

<a id="section-ax"></a>

### AX - The lobby and chats without Steam, after the portrait cache (decisions.md D277) — **passed 2026-12-01**; the desk traders showed the robot and a player without Steam a letter, as expected

One machine, two copies of the game, no Steam. Run on a locally exported debug
build containing D277 (a release build has no DEV panel). Checks that moving the
lobby onto the shared portrait cache broke nothing where there are no portraits;
real Steam portraits are not tested here (see D277). To check a checkout before
exporting: `src/ui/avatar_cache.gd` exists. The copies are called **A** (the host)
and **B**.

1. Open the folder holding the exported build (`stalks-build`) in File Explorer.
2. Double-click `StalksStalksStalks.exe`. This is A.
3. Double-click `StalksStalksStalks.exe` again. This is B.
4. On A, find the **DEV** panel in the top-left corner.
5. If the button under **Port** reads **Stalks Stalks Stalks**, click it once so it reads **StalkleHeads**.
6. On A, click **HOST**.
7. If Windows asks to allow the game through the firewall, click **Allow**.
8. On B, click **JOIN** on the DEV panel.
9. Check both lobbies list two players, with no picture beside either name.
10. On B, click **READY**.
11. On A, click **START**.
12. On both, click **Close** on the news if it is showing.
13. On A, click **MESSAGES**.
14. On A, click **B**'s name.
15. Check the bar shows a square with a green border holding the first letter of B's name, not a picture.
16. On A, click A's own name, marked **(you)**.
17. Check the notes' bar shows a square with the first letter of A's name.

**Report:** any step that did not match, and any error window.

<a id="section-ay"></a>

### AY - StalkleHeads: the robot in a trader's chat (decisions.md D278) — **passed 2026-11-30**

One machine, no Steam. Run on a locally exported build containing D278. To check a
checkout before exporting: `assets/sprites/bot_avatar.png` exists.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **Close** on the news, if it is open.
6. Click **MESSAGES**.
7. Click **A. Value** under **DESK**.
8. Check the square at the left of that chat's bar shows the robot inside a bright green border, not the letter **A**.
9. Check the robot's pixels are sharp, not blurred.
10. Click **You** under **PLAYERS**.
11. Check your notes' square still shows the first letter of your name.
12. Click **C. Income** under **DESK**.
13. Check it shows the same robot.

**Report:** any step that did not match, and a screenshot if the robot looks blurred, clipped or too dark to see.

<a id="section-az"></a>

### AZ - StalkleHeads: chat rooms (decisions.md D279-D283) — **passed 2026-12-01**

One machine, three copies of the game, no Steam. Run on a locally exported debug
build containing D283 (a release build has no DEV panel). To check a checkout
before exporting: `assets/themes/stalks_theme.tres` contains `PopoverBox`. The
copies are called **A** (the host), **B** and **C**; "B's name" means the name
B's copy shows for its own player.

1. Open the folder holding the exported build (`stalks-build`) in File Explorer.
2. Double-click `StalksStalksStalks.exe`. This is A.
3. Double-click `StalksStalksStalks.exe` again. This is B.
4. Double-click `StalksStalksStalks.exe` a third time. This is C.
5. On A, find the **DEV** panel in the top-left corner.
6. If the button under **Port** reads **Stalks Stalks Stalks**, click it once so it reads **StalkleHeads**.
7. On A, click **HOST**.
8. If Windows asks to allow the game through the firewall, click **Allow**.
9. On B, click **JOIN** on the DEV panel.
10. On C, click **JOIN** on the DEV panel.
11. On B, click **READY**.
12. On C, click **READY**.
13. On A, click **START**.
14. On all three, click **Close** on the news if it is showing.
15. On all three, click **MESSAGES**.
16. On A, right-click B's name in the list on the right.
17. Check a small menu appears there with **Open Chat** and **Create Chat Room**.
18. Click **Create Chat Room**.
19. Check a panel titled **Create Chat Room** replaces the chats, with a tick box for B (ticked) and one for C, and no desk traders.
20. Click **CREATE**.
21. Check **A room needs a name.** shows in red and the panel stays.
22. Type `Bulls` in the name box.
23. Click **CREATE**.
24. Check the panel closes and a chat called **Bulls** opens, its bar holding **A** in its square, the name, **MEMBERS**, and **LEAVE** on the far right.
25. Check A's list reads **PLAYERS**, ALL PLAYERS, the three players, then **CHAT ROOMS** with **Bulls** under it, then **DESK**.
26. Check the Bulls chat shows, in faint text, A's name followed by **created the room.**, then B's name followed by **has joined.**
27. On B, check **Bulls** is listed under **CHAT ROOMS** with a yellow dot.
28. On C, check the list has no **CHAT ROOMS** heading.
29. On B, click **Bulls**.
30. On B, type `hi` and press Enter.
31. On A, check the Bulls chat shows B's name, then **: hi**.
32. On C, check the MESSAGES tab's dot is not yellow.
33. On B, click **MEMBERS** in the Bulls bar.
34. Check a small box with a bright green border sits in the top right corner of the chat's lines, and MEMBERS is lit.
35. Check the box lists A's name marked **Admin** and B's name with no mark, and has no **KICK** or **INVITE** buttons.
36. On B, click on the chat's lines, outside the box.
37. Check the box closes and MEMBERS is no longer lit.
38. On A, click **MEMBERS** in the Bulls bar.
39. Check **KICK** is beside B and not beside A, C is below a line with **INVITE** beside it, and KICK, INVITE and CLOSE are the same width.
40. On A, click **INVITE** beside C.
41. Check C moves above the line, with **KICK** beside it.
42. On C, check **Bulls** now shows under **CHAT ROOMS** with a yellow dot.
43. On C, click **Bulls**.
44. Check C sees A's name followed by **invited** and C's name, then C's name followed by **has joined.**
45. On A, click **KICK** beside B.
46. On B, check **Bulls** is gone from the list and its chat has closed.
47. On A, click **MEMBERS**.
48. Check the box closes.
49. On A, click **LEAVE** in the Bulls bar.
50. Check A's Bulls chat closes and **Bulls** is gone from A's list.
51. On C, check the Bulls chat shows A's name followed by **left.**, then C's name followed by **is the Admin now.**
52. On C, right-click **Bulls** in the list.
53. Check the menu shows **Open Chat**, **Members...** and **Leave Room**.
54. Click **Members...**.
55. Check the box opens in the top right corner of the chat's lines, with C's name marked **Admin**.
56. Click **CLOSE** in the box.
57. On C, right-click the name **Bulls** in the chat's bar.
58. Check a menu appears with **Leave Room** only.
59. Click **Leave Room**.
60. Check **Bulls** and the **CHAT ROOMS** heading are gone from C's list.
61. Close all three copies.
62. Double-click `StalksStalksStalks.exe`.
63. Click **SINGLE PLAYER**.
64. Set **Game** to **StalkleHeads**.
65. Click **START**.
66. Click **Close** on the news, if it is open.
67. Click **MESSAGES**.
68. Right-click **A. Value** under **DESK**.
69. Check no menu appears: a solo game has no chat rooms.

**Report:** any step that did not match, a screenshot of the menu or the box if
it looks wrong, and any line in a room whose wording you want changed.

<a id="section-ba"></a>

### BA - StalkleHeads: Block and Unblock in a player's menu (decisions.md D284) — **passed 2026-12-01**

One machine, two copies of the game, no Steam. Run on a locally exported debug
build containing D284 (a release build has no DEV panel). To check a checkout
before exporting: `src/ui/widgets/room_menu.gd` contains `UNBLOCK`. The copies
are called **A** (the host) and **B**.

1. Open the folder holding the exported build (`stalks-build`) in File Explorer.
2. Double-click `StalksStalksStalks.exe`. This is A.
3. Double-click `StalksStalksStalks.exe` again. This is B.
4. On A, find the **DEV** panel in the top-left corner.
5. If the button under **Port** reads **Stalks Stalks Stalks**, click it once so it reads **StalkleHeads**.
6. On A, click **HOST**.
7. On B, click **JOIN** on the DEV panel.
8. On B, click **READY**.
9. On A, click **START**.
10. On both, click **Close** on the news if it is showing.
11. On both, click **MESSAGES**.
12. On A, right-click B's name in the list on the right.
13. Check the menu shows **Open Chat**, **Create Chat Room** and **Block**.
14. Click **Block**.
15. Check B's name in A's list is gray and ends **(blocked)**.
16. On B, click A's name in the list.
17. On B, type `hi` and press Enter.
18. On A, check B's name has no yellow dot.
19. On A, right-click B's name.
20. Check the menu shows **Unblock** in place of Block.
21. Click **Unblock**.
22. Check B's name in A's list is no longer gray and has no **(blocked)**.
23. On A, right-click A's own name.
24. Check the menu has no **Block**.
25. On A, right-click **A. Value** under **DESK**.
26. Check the menu has no **Block**.

**Report:** any step that did not match.

<a id="section-bb"></a>

### BB - StalkleHeads: the MUSIC tab (music-player-plan.md, decisions.md D287-D297) — ✅ passed 2026-12-02

**Every step passed on 2026-12-02**, on a build with the real LO-FI crusher
(D297), the muted speaker's green border and the play triangle set one
pixel right.

One machine, two copies of the game, no Steam. Run on a locally exported debug
build containing D297 (**Project → Reload Current Project** in the editor
before exporting; see exporting.md), **exported from a folder that has the music** in
`assets/audio/soundtracks/` (it is gitignored, so a fresh clone has none; see
development.md). To check a checkout before exporting:
`src/ui/widgets/music_lofi.gd` exists. Wear headphones or keep the
speakers low: both copies play. The copies are called **A** (the host) and
**B**.

1. Open the folder holding the exported build (`stalks-build`) in File Explorer.
2. Double-click `StalksStalksStalks.exe`. This is A.
3. On A's title screen, click **SETTINGS**.
4. Check there is a **Music** slider under the volume slider, and both sliders are green bars with a green block for a handle.
5. Drag the **Music** slider to 80.
6. Close the settings.
7. Double-click `StalksStalksStalks.exe` again. This is B.
8. On A, find the **DEV** panel in the top-left corner.
9. If the button under **Port** reads **Stalks Stalks Stalks**, click it once so it reads **StalkleHeads**.
10. On A, click **HOST**.
11. On B, click **JOIN** on the DEV panel.
12. On B, click **READY**.
13. On A, click **START**.
14. On both, click **Close** on the news if it is showing.
15. Check both show a **MUSIC** tab right after **MESSAGES**, with a gray square on it.
16. On A, click the word **MUSIC**.
17. Check the track list starts with **50** and the HOLDINGS panel is open on the right.
18. Check the **Volume** slider reads 80%.
19. On A, click the play button (a triangle) in the row of buttons under the list.
20. Check neither copy makes a sound, and the symbol on both MUSIC tabs is a gray triangle.
21. On A, click the triangle on the **MUSIC** tab.
22. Check A plays track 50, the triangle turns white, and A stays on the MUSIC tab.
23. On B, click the triangle on B's **MUSIC** tab, not the word.
24. Check B plays the same track at about the same point, and B is still on the EXCHANGE tab.
25. On B, click the word **MUSIC**.
26. Check the bars at the top of the middle column move with the music, mostly green, with the loudest moments reaching yellow and orange.
27. Check the thin bar under the track name fills slowly from the left, and the time beside the name counts up.
28. On B, drag the **Volume** slider on the MUSIC tab to 100%.
29. On B, press Esc.
30. Drag the effects volume slider (the one above **Music**) to 100% and let go.
31. Check the music is about as loud as the sound that played when you let go.
32. Close the menu.
33. On B, click the pause button (two bars).
34. Check both copies go quiet, both tabs show two bars, the pause button is lit, the bar under the track name stops, and the bars in the middle column fall.
35. On A, click the play button.
36. Check both play again from where they paused.
37. On B, click the next button (a triangle and a bar).
38. Check both move to track 49.
39. On A, click the back button (a bar and a triangle, left of play) within three seconds of the track starting.
40. Check both go back to track 50.
41. On B, double-click track **45** in the list.
42. Check both play track 45, and both lists show the triangle beside 45.
43. On A, scroll the list down until track **37** shows; its name ends in "...".
44. Point at track 37's name and hold still.
45. Check the name scrolls, then stops when the pointer leaves it.
46. On B, drag track **40** up and drop it on the top half of track **49**.
47. Check both lists show 40 between 50 and 49.
48. On A, drag track **38** up and drop it on the top half of the first track in the list.
49. Check both lists show 38 first.
50. On B, click the shuffle button (two crossed arrows, right of the next button).
51. Check the shuffle button turns from gray to green with a green border, on both copies.
52. On A, click the next button three times.
53. Check both play the same tracks, and not in list order.
54. On B, click the shuffle button again.
55. Check it turns gray on both copies.
56. On B, click the speaker button left of the **Volume** slider.
57. Check B goes quiet, the speaker shows a red cross and a bright green border, the slider dims, B's tab symbol turns gray, and A keeps playing.
58. On B, click the speaker button again.
59. On A, drag the **Volume** slider to 20%.
60. Check A gets quieter and B does not.
61. On A, press Esc.
62. Check the **Music** row in the menu reads 20.
63. Drag the effects volume slider to 30 and let go.
64. Check the sound that plays is quieter than at 100.
65. Close the menu.
66. Press Esc.
67. Check the effects slider reads 30 and **Music** reads 20.
68. Close the menu.
69. On A, click **ON** in the middle column.
70. Click the list beside **ON** and pick **Bass**.
71. Check A's music has more low end, and B's does not change.
72. On A, drag across the ten bands from the top of the first to the bottom of the last.
73. Check the bands follow the pointer and the list beside **ON** goes blank.
74. Click the list and pick **Flat**.
75. Check the bands are level.
76. On A, click **LO-FI** at the bottom of the middle column.
77. Check it lights, both numbers stay green (16 bit, 44 kHz), and the music does not change.
78. Click the arrow right of **16 bit** once.
79. Check it reads **8 bit** in yellow, A's music sounds gritty, and B's does not change.
80. Click the arrow right of **44 kHz** once.
81. Check it reads **11 kHz** in yellow, the music sounds metallic and crunchy, and it carries on from where it was without skipping back.
82. Click **LO-FI**.
83. Check the music sounds clean again, carries on from where it was, and the numbers turn green but still read 8 and 11.
84. Click **LO-FI** again.
85. On A, click the stop button (a square).
86. Check both go quiet, both tab symbols are gray squares, the stop button is lit, and the bar under the track name is empty.
87. Close B.
88. Close A.
89. Double-click `StalksStalksStalks.exe`. This is A again.
90. Check the title screen is silent.
91. Click **SETTINGS** and check **Music** reads 20.
92. Close the settings.
93. If the button under **Port** on the DEV panel reads **Stalks Stalks Stalks**, click it once so it reads **StalkleHeads**.
94. Click **HOST**.
95. Click **START**.
96. Click **Close** on the news if it is showing.
97. Click **MUSIC**.
98. Check **ON** is lit and the bands are flat, as they were left.
99. Check **LO-FI** is lit and reads **8 bit** and **11 kHz**.
100. Click **LO-FI** to turn it off.

**Report:** any step that did not match; whether the bars look like they
follow the music and reach yellow often enough; whether LO-FI at 8 bits
and 11 kHz sounds like the samples you listened to; and any crackle or gap
while it is on.

<a id="section-bc"></a>

### BC - StalkleHeads: a company named in a whisper opens its page (decisions.md D299) — **passed 2026-12-01**

One machine, no Steam. Run on a locally exported build containing D299; to check a
checkout before exporting, `src/ui/widgets/whisper_row.gd` contains `linked_words`.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year**.
6. Click **Close** on the news.
7. Press **Ready for New Year**.
8. Click **Close** on the news.
9. Click **MARKET**.
10. Under **WHISPERS FROM THE AVENUE**, find a whisper whose words name a company.
11. Check that company's name is underlined and the rest of the words are not.
12. Check the words look the same as before: same color, size and line spacing.
13. Rest the mouse on the words and check the tooltip still says the claim plainly.
14. Click the company's name.
15. Check the **COMPANY** tab opens on that company.
16. Click **MARKET**.
17. Find a whisper about an industry, if there is one, and check nothing in it is underlined.
18. Click **VIEW HISTORY**.
19. Click a company's underlined name in the history.
20. Check the **COMPANY** tab opens on that company.
21. Check that **COMPANY** tab's whispers, under its news, have nothing underlined.
22. Click **MARKET** and check the history is closed.
23. Close the game window.

<a id="section-bd"></a>

### BD - StalkleHeads: market news chosen by the year it is shown in (decisions.md D301) — **passed 2026-12-02**

One machine, then two copies, no Steam. Run on a locally exported build
containing D301; to check a checkout before exporting, `src/sim/moves_before_news.gd`
exists. The shipped market news has lines marked bull and bear; this checks
they now match the year they are shown in.

**One machine**

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Set **Years** to **20**.
5. Click **START**.
6. Press **Ready for New Year**.
7. In the news panel, note the market news headline and the mood in THE YEAR IN REVIEW ("-> BULL!!!" or "-> BEAR!!!").
8. Click **Close**.
9. Repeat steps 6 to 8 until year 10.
10. Open `src/data/news/market.tres` in a text editor, and for each noted headline find its `mood` (1 is bull, 2 is bear, 0 is either).
11. Check that each headline marked bull was noted in a BULL year and each marked bear in a BEAR year. A headline with an amount may have tipped its own year the other way; note any such year.
12. Close the game window.

**A news item with an amount**

13. Start the game.
14. Click **SINGLE PLAYER**.
15. Set **Game** to **StalkleHeads**.
16. Click **START**.
17. Press **Ready for New Year** and click **Close**, until the market news headline is one of these four (each moves one industry):
    - "Is Blue Chew the Answer This Economy Needs?" - Consumer Goods, +5
    - "Will Mr. Market Find the Energy to Stand Back Up?" - Energy, +5
    - "Citizens Take to the Streets as the War on Christmas Ends" - Consumer Goods, +10
    - "If you're not panicking, you should be!" - Financial Services, -20
18. Click **COMPANY** and walk with the arrows to a company in that industry.
19. Check the ledger's event line shows that amount.
20. Check the company's change for the year includes that amount.
21. Close the game window.

**Two copies**

22. Open the folder holding the exported build (`stalks-build`) in File Explorer.
23. Double-click `StalksStalksStalks.exe`. This is A.
24. Double-click `StalksStalksStalks.exe` again. This is B.
25. On A, find the **DEV** panel in the top-left corner.
26. If the button under **Port** reads **Stalks Stalks Stalks**, click it once so it reads **StalkleHeads**.
27. On A, click **HOST**.
28. On B, click **JOIN** on the DEV panel.
29. On B, click **READY**.
30. On A, click **START**.
31. On both, press **Ready for New Year**, then click **Close** on the news.
32. Repeat step 31 four more times.
33. Check A and B showed the same market news headline every year.
34. Check A and B show the same prices on **EXCHANGE**.
35. On B, press Escape, then **Leave Game**, then confirm.
36. On B, press **REJOIN GAME**.
37. Check B shows the same headline and prices as A for the current year.
38. On both, keep pressing **Ready for New Year** and clicking **Close** until the final results show.
39. Check both show the same final results.
40. Close both game windows.

<a id="section-be"></a>

### BE - StalkleHeads: movement conditions on news (decisions.md D302) — **passed 2026-12-02**

In the Godot editor, then the game run from the editor. No Steam, no second
copy. To check a checkout first, `src/data/move_condition.gd` exists. No
shipped news line has a condition yet, so part 2 adds one for the test and
part 3 takes it out again.

**Part 1: the News Flow tab**

1. Open the project in the Godot editor.
2. Click **News Flow** at the top of the editor, beside **2D**, **3D**, **Script** and **AssetLib**.
3. In the item list on the left, type `ind_consumer_up_1` in the search box.
4. Click **ind_consumer_up_1** in the list.
5. Check the details panel on the right shows a **Move Conditions** row with an **Add a movement condition** button.
6. Click **Add a movement condition**.
7. Check a row appears with a dropdown reading **Its own subject**, five checkboxes (Crash, Down, Flat, Up, Surge) and a **Remove** button.
8. Click the dropdown in that row.
9. Click **Industry: Energy (energy)**.
10. Tick **Up**.
11. Tick **Surge**.
12. Check the item's box on the chart shows `Needs: energy: Up, Surge`.
13. Press **Ctrl+Z**.
14. Check the box shows `Needs: energy: Up`.
15. Press **Ctrl+Y**.
16. Check the box shows `Needs: energy: Up, Surge` again.
17. Click **Add a movement condition** again.
18. In the new row, tick **Down**. Leave its dropdown on **Its own subject**.
19. Check the box shows `Needs: energy: Up, Surge or its own: Down`.
20. Click **Remove** on the second row.
21. Check the box shows `Needs: energy: Up, Surge`.

**Part 2: in the game**

22. Press **Ctrl+S** to save.
23. Note the item's text, shown in the details panel's **Text** row.
24. Press **F5** to run the game.
25. Click **SINGLE PLAYER**.
26. Set **Game** to **StalkleHeads**.
27. Set **Years** to **20**.
28. Click **START**.
29. Press **Ready for New Year**.
30. Click **Close** on the news.
31. Click **INDUSTRIES**.
32. Note Energy's move for the year, and whether Consumer Goods' headline is the noted text.
33. Repeat steps 29 to 32 until year 10.
34. Check the noted text appeared only in years Energy moved more than +3%. It may not appear at all: it also needs Consumer Goods to be Up.
35. Close the game window.

**Part 3: putting it back**

36. In the News Flow tab, click the same item again.
37. Click **Remove** on its condition row.
38. Check the box no longer shows `Needs`.
39. Press **Ctrl+S** to save.
40. Close the Godot editor.

<a id="section-bf"></a>

### BF - News Flow tab: a box opened or added is brought into view (decisions.md D303) — **passed 2026-12-02**

In the Godot editor. To check a checkout first, `news_chart.gd` has a function
named `bring_into_view`.

1. Open the project in the Godot editor.
2. Click **News Flow** at the top of the editor.
3. Drag the chart with the middle mouse button until no box can be seen.
4. In the item list on the left, double-click any item.
5. Check the item's box is on screen and selected.
6. Drag the chart with the middle mouse button until no box can be seen.
7. In the item list, double-click an item from a different chain.
8. Check that item's box is on screen and selected.
9. With a box shown, drag the chart so that box sits at the very left edge of the view, with an empty area to its right.
10. In the details panel on the right, open the **Add a requirement...** dropdown.
11. Click an item that is not on the chart.
12. Check the chart scrolls so the newly added box is on screen.
13. Press **Ctrl+Z** to take the requirement back off.
14. Close the Godot editor. If it asks to save, click **Don't Save**.

<a id="section-bg"></a>

### BG - StalkleHeads source reputation (decisions.md D304) — **passed 2026-12-02**, on the first run

One machine, no Steam. Run on a locally exported build containing D304. To check a
checkout before exporting: the folder `src/sim` contains `source_reputation.gd`.

A source's word now moves with how its whispers come out. When one changes, the
history says so.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Set **Years** to **30**.
5. Click **START**.
6. Press **Ready for New Year**.
7. Click **Close** on the news.
8. Repeat steps 6 and 7 until the year shown is 15.
9. Click **MARKET**.
10. Click **VIEW HISTORY**.
11. Look for a line under a year heading like "B. Whisper: Credible → Hit-or-miss".
12. If there is none, click **CLOSE**, repeat steps 6 and 7 five more times, then click **VIEW HISTORY** again.
13. Write down the name and the two words on the first such line you find.
14. Check that name's whispers in that year and the years above it show the second word, up to that name's next change line.
15. Check that name's whispers in the years below the line show the first word.
16. Click **CLOSE**.
17. Check each current whisper shows a name with a word in brackets under it.

**Report:** any step that did not match; whether no change line appeared by year 20.

<a id="section-bh"></a>

### BH - StalkleHeads: the Company tab's earnings table is a grid (decisions.md D307) — **passed 2026-12-02**

One machine, no Steam. Run on a locally exported build containing D307. To check a
checkout before exporting: `src/ui/widgets/cell_row.gd` has a function named
`set_cell_shown`.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Set **Years** to **20**.
5. Click **START**.
6. Press **Ready for New Year**.
7. Click **Close** on the news.
8. Click **COMPANY**.
9. Check the table has two year columns, "Year 0" and "Year 1", and the grid ends right after "Year 1", with no empty columns.
10. Press **Ready for New Year**.
11. Click **Close** on the news.
12. Click **COMPANY**.
13. Check the table now has three year columns, ending at "Year 2".
14. Repeat steps 10 and 11 until the year shown is 17.
15. Click **COMPANY**.
16. Check the table has five year columns, "Year 13" to "Year 17".
17. Check **TABLE** is highlighted above the table.
18. Check dark lines run between every row and every column of the table, and around its outside.
19. Check the Expenses, Margin and Price rows have a lighter background than the rows around them.
20. Check each year heading is whole and none touches the next.
21. Check no number in the table is cut off at either edge of its cell.
22. Check each number has a gap between it and the line on its right.
23. Check each row caption has a gap between it and the line on its left.
24. Click the **>** at the right of the company name until a company with six-figure revenue is shown, or eight times.
25. Repeat steps 20 to 23 for that company.
26. Click **PRICE**.
27. Check the chart shows.
28. Click **TABLE**.
29. Check the grid is back as before.

**Report:** any step that did not match, with a screenshot.

<a id="section-bi"></a>

### BI - Just one more turn: playing a solo match on (decisions.md D308) — **passed 2026-12-03**

One machine, no Steam. Run on a locally exported build containing D308. To check a
checkout before exporting: the file `src/sim/money_rules.gd` exists.

**Part 1 - the base game.**

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **Stalks Stalks Stalks**.
4. Set **Years** to **2**.
5. Click **START**.
6. Check the top of the board reads **Year: 0/2**.
7. Press **Ready for New Year**.
8. Press **Ready for New Year**.
9. Check the button now reads **Finish Year 2**.
10. Press **Finish Year 2**.
11. Check the result screen shows **You win**.
12. Check the detail line ends **after 2 years**.
13. Check there is a button **JUST ONE MORE TURN**.
14. Check its text fits inside the button.
15. Check all four buttons fit inside the card, side by side.
16. Click **JUST ONE MORE TURN**.
17. Check the board is back.
18. Check the top of the board reads **Year: 3**.
19. Check the bottom button reads **Ready for New Year**.
20. Buy one share of any stalk.
21. Check the purchase goes through.
22. Press **Ready for New Year**.
23. Check the board stays up, and reads **Year: 4**.
24. Press **Ready for New Year**.
25. Check the board reads **Year: 5**.
26. Press **Escape**.
27. Click **LEAVE TO TITLE SCREEN**.
28. Click **Leave**.
29. Check the title screen shows, with no result screen first.

**Part 2 - StalkleHeads.**

30. Click **SINGLE PLAYER**.
31. Set **Game** to **StalkleHeads**.
32. Set **Years** to **2**.
33. Click **START**.
34. Press **Ready for New Year**.
35. Click **Close** on the news.
36. Press **Ready for New Year**.
37. Click **Close** on the news.
38. Press **Finish Year 2**.
39. Click **Close** on the news, if it shows.
40. Click **JUST ONE MORE TURN**.
41. Check the board reads **Year: 3**.
42. Press **Ready for New Year**.
43. Check the news shows for year 4.
44. Click **Close** on the news.
45. Click **MARKET**.
46. Check the mood strip's year numbers carry on past 2, and years 1 to 4 each have **B** or **b** under them.
47. Press **Ready for New Year** six more times, clicking **Close** on the news each time.
48. Check the board reads **Year: 10**.
49. Click **MARKET**.
50. Check the mood strip's last marked year is 10.
51. Click **COMPANY**.
52. Check the price chart shows candles up to year 10.

**Part 3 - the pause menu.**

53. Press **Escape**.
54. Check the menu has a **RESULTS** button.
55. Click **YEAR BY YEAR**.
56. Check the list has one row for each year from 1 to 10.
57. Check every row has a year, a mood, a net worth and a description.
58. Press **Escape**.
59. Check the menu's buttons are back.
60. Click **RESULTS**.
61. Check the result screen shows **You win**.
62. Check the detail line ends **after 9 years**.
63. Check there is no **View board** button.
64. Click **YEAR BY YEAR** on the result screen.
65. Check the list runs to year 10.
66. Click **JUST ONE MORE TURN**.
67. Check the board is back and reads **Year: 10**.
68. Press **Escape**.
69. Click **LEAVE TO TITLE SCREEN**.
70. Click **Leave**.
71. Click **SINGLE PLAYER**.
72. Set **Years** to **10**.
73. Click **START**.
74. Press **Ready for New Year** three times, clicking **Close** on the news each time if it shows.
75. Press **Escape**.
76. Check there is no **RESULTS** button.
77. Click **YEAR BY YEAR**.
78. Check the list has rows for years 1 to 3.
79. Click **BACK**.
80. Click **BACK TO THE GAME**.

<a id="section-bj"></a>

### BJ - Long tooltips wrap beneath the pointer (decisions.md D309) — **passed 2026-12-03**

One machine, no Steam. Run on a locally exported build containing D309. To check a
checkout before exporting: `tests/unit/test_conventions.gd` has a test named
`test_every_tooltip_is_wrapped_to_the_house_width`.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **Stalks Stalks Stalks**.
4. Set **Years** to **20**.
5. Click **START**.
6. Press **Ready for New Year** until the year shown is 15.
7. Press **Escape**.
8. Click **YEAR BY YEAR**.
9. Find a row whose WHAT HAPPENED ends in "...".
10. Hold the mouse over that row's WHAT HAPPENED text.
11. Check the tooltip shows the whole text over several short lines.
12. Check the tooltip appears just below the mouse pointer.
13. Check no part of the tooltip is cut off by the edge of the window.
14. Click **BACK**.
15. Click **BACK TO THE GAME**.
16. Press **Ready for New Year** until the result screen shows.
17. Click **YEAR BY YEAR**.
18. Repeat steps 9 to 13 on this list.

<a id="section-bk"></a>

### BK - Holdings hover and the margin call's forced sale (decisions.md D310, D311, D312) — **passed 2026-12-03**

One machine, no Steam. Run on a locally exported build containing D312. To check a
checkout before exporting: the file `src/ui/widgets/margin_sale_panel.gd` exists.

Seeds 113, 174 and 196 each lead to a real margin call at the next year end when the
stalk and share count named below are bought on margin in year 1, and the forced sale
does not wipe the player out. They were found by playing each seed through the
session headlessly on 2026-12-03. If a later change to the market moves them, step 26
will not show MARGIN CALL; the same checks are covered by
`tests/unit/test_margin_screen.gd`.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Check the **Margin** row's box is ticked.
5. Type **113** in **Seed**.
6. Click **START**.
7. Click **Ready for New Year**.
8. Close the news.
9. Check the year shown is 1.
10. Click **MARGIN** in the bottom-left corner.
11. Check **Show what a margin call sold**, beside **Close**, is ticked. If it is not ticked, click it.
12. Tick **Buy on margin**.
13. Close the MARGIN dialog.
14. On the **EXCHANGE** tab, find the row **TEAM**.
15. Type **92** in TEAM's box.
16. Click TEAM's **BUY**.
17. If a question starting **This buy costs** appears, click **Buy on margin**.
18. Click **HOLDINGS** on the right.
19. Hold the mouse over **TEAM** on the holding row.
20. Check the tooltip reads **Teamsters Pension Fund**, and under it a signed percent such as **+21%**, green if it starts with +, red if it starts with -.
21. Hold the mouse over the **92** on the same row.
22. Check the same tooltip appears.
23. Click **Ready for New Year**.
24. Close the news.
25. Check the year shown is 2.
26. Check the HOLDINGS panel shows **MARGIN CALL** in red.
27. Click **Ready for New Year**.
28. Check a question appears starting **You have a margin call**.
29. Check that under the question there is a line starting **TEAM:**, then a number of shares, **at**, a price, and an amount.
30. Check the price on that line is the PRICE in TEAM's row on the EXCHANGE tab.
31. Check the amount on that line is the amount in the question's sentence **of stalks will be sold**.
32. Write down the TEAM line.
33. Click **Ready anyway**.
34. Check a panel titled **SOLD FOR THE MARGIN CALL** appears in front of the news.
35. Check its TEAM line is the line written down at step 32.
36. Check **Total:** shows the same amount.
37. Check **Don't show again** is not ticked.
38. Click **Close**.
39. Close the news if it is showing.
40. Press **Escape**.
41. Click **LEAVE TO TITLE SCREEN**.
42. Click **SINGLE PLAYER**.
43. Set **Game** to **StalkleHeads**.
44. Type **174** in **Seed**.
45. Click **START**.
46. Repeat steps 7 to 14.
47. Type **70** in TEAM's box.
48. Repeat steps 16 and 17.
49. Repeat steps 23 to 27.
50. Click **Ready anyway**.
51. Check the **SOLD FOR THE MARGIN CALL** panel appears.
52. Tick **Don't show again**.
53. Click **Close**.
54. Close the news if it is showing.
55. Press **Escape**.
56. Click **LEAVE TO TITLE SCREEN**.
57. Click **SINGLE PLAYER**.
58. Set **Game** to **StalkleHeads**.
59. Type **196** in **Seed**.
60. Click **START**.
61. Click **Ready for New Year**.
62. Close the news.
63. Click **MARGIN** in the bottom-left corner.
64. Check **Show what a margin call sold** is not ticked.
65. Tick **Buy on margin**.
66. Close the MARGIN dialog.
67. Type **89** in **BBBB**'s box.
68. Click BBBB's **BUY**.
69. If a question starting **This buy costs** appears, click **Buy on margin**.
70. Repeat steps 23 to 27.
71. Click **Ready anyway**.
72. Check no **SOLD FOR THE MARGIN CALL** panel appears.
73. Check the bottom bar reads **Margin call sale** with an amount.
74. Close the news if it is showing.
75. Click **MARGIN** in the bottom-left corner.
76. Click **Show what a margin call sold** so it is ticked.
77. Close the MARGIN dialog.
78. Press **Escape**.
79. Click **LEAVE TO TITLE SCREEN**.
80. Click **SINGLE PLAYER**.
81. Set **Game** to **StalkleHeads**.
82. Type **196** in **Seed**.
83. Click **START**.
84. Repeat steps 7 to 14.
85. Type **89** in **BBBB**'s box.
86. Click BBBB's **BUY**.
87. If a question starting **This buy costs** appears, click **Buy on margin**.
88. Repeat steps 23 to 27.
89. Click **Ready anyway**.
90. Check the **SOLD FOR THE MARGIN CALL** panel appears.
91. Click **Close**.
92. Press **Escape**.
93. Click **LEAVE TO TITLE SCREEN**.
94. Click **SINGLE PLAYER**.
95. Set **Game** to **Stalks Stalks Stalks**.
96. Click **START**.
97. Click **Ready for New Year**.
98. Close the news.
99. Type **1** in the box of the first row under **Available Stalks**.
100. Click that row's **BUY**.
101. Hold the mouse over the stalk's name under **Your Stalks**.
102. Check the tooltip shows the stalk's full name, and under it a signed percent such as **+6%**.
103. Click **Ready for New Year**.
104. Close the news.
105. Click **LOANS** in the bottom-left corner.
106. Check there is no **Show what a margin call sold** box.

<a id="section-bl"></a>

### BL - Checkboxes in the game's colors (decisions.md D313, D314) — **passed 2026-12-03**

One machine, no Steam. Run on a locally exported build containing D313. To check a
checkout before exporting: the file `assets/sprites/ui/checkbox_checked.png` exists.

A themed box is small and dark with a thin frame. Ticked, the frame is green with a
solid green square inside. Godot's own box, which should appear nowhere, is white with
a black tick.

1. Start the game.
2. Click **SETTINGS**.
3. Check the **Fullscreen**, **CRT**, **News** and **Margin** boxes are themed.
4. Click the **CRT** box.
5. Check it shows the green square.
6. Click the **CRT** box again.
7. Check the square is gone.
8. Click **SINGLE PLAYER**.
9. Check the **Loans** box is themed.
10. Click **HOST ONLINE**.
11. Check the **Invite only** box is themed.
12. Click **SINGLE PLAYER**.
13. Set **Game** to **StalkleHeads**.
14. Click **START**.
15. Click **Ready for New Year**.
16. Check the news panel's **Don't show again** box is themed, if the news shows.
17. Close the news.
18. Click **MARGIN** in the bottom-left corner.
19. Check the **Buy on margin** and **Show what a margin call sold** boxes are themed.
20. Hold the mouse over **Buy on margin**'s words.
21. Check the words turn green.
22. Close the MARGIN dialog.
23. Type **1** in the first row's box on the **EXCHANGE** tab.
24. Click that row's **BUY**.
25. Click **HOLDINGS** on the right.
26. Hold the mouse over the ticker on the holding row.
27. Check the tooltip shows the full name, and under it a percent: green if it starts with +, red if it starts with -, gray if it is 0%.

<a id="section-bm"></a>

### BM - A dropdown's choice marks in the game's colors (decisions.md D315) — **passed 2026-12-03**

One machine, no Steam. Run on a locally exported build containing D315. To check a
checkout before exporting: the file `assets/sprites/ui/radio_checked.png` exists.

A themed mark is a small round ring with a thin frame. The chosen one is green with a
green dot inside. Godot's own mark, which should appear nowhere, is a gray disc or a
white ring.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Click the **Game** dropdown.
4. Check the chosen game has the green ring with a dot, and the other a plain ring.
5. Click **StalkleHeads**.
6. Click the **Game** dropdown.
7. Check the dot is now on **StalkleHeads**.
8. Click **StalkleHeads** to close the list.
9. Click **SETTINGS**.
10. Click the **Resolution** dropdown.
11. Check the marks are themed.
12. Press **Escape** to close the list.
13. Click **SINGLE PLAYER**.
14. Click **START**.
15. Click **MUSIC**.
16. Click the equalizer's preset dropdown.
17. Check the marks are themed.

<a id="section-bn"></a>

### BN - Playing a networked match on (decisions.md D332) — **passed 2026-12-04**

Two Steam accounts on two machines, **A** and **B**. A hosts. Run on locally
exported builds containing D332. To check a checkout before exporting:
`tests/unit/test_one_more_turn_networked.gd` exists.

`test_one_more_turn_networked.gd` covers the match itself over a real socket.
What only this run can show is Steam's half: the lobby going back to playing and
REJOIN GAME after playing on.

**Part 1 - before the host chooses.**

1. On A, start the game.
2. On A, click **HOST ONLINE**.
3. On A, set **Years** to **2**.
4. On A, click the **HOST ONLINE** button at the bottom right.
5. On B, start the game.
6. On B, click **JOIN GAME**.
7. On B, pick A's game from the list.
8. On B, press **READY**.
9. On A, press **START**.
10. On both machines, press the button at the bottom right until the result screen shows, clicking **Close** on the news each time if it shows.
11. On A, check the buttons are **View board**, **Main menu**, **JUST ONE MORE TURN** and **Return to lobby**.
12. On B, check the buttons are **View board**, **Main menu**, **Request to Play On** and **Request rematch**.
13. On B, click **Request to Play On**.
14. On B, check the button now reads **Play On requested** and cannot be clicked.
15. On A, check the line above the buttons reads **<B's name> asked to play on.**

**Part 2 - the host plays on.**

16. On B, click **View board**.
17. On A, click **JUST ONE MORE TURN**.
18. On A, check the board reads **Year: 3**, with no "/2".
19. On A, check B's dot in the rankings is red.
20. On B, check the bottom bar reads **<A's name> has continued the game**.
21. On B, check the bottom button reads **BACK TO RESULTS**.
22. On B, click **BACK TO RESULTS**.
23. On B, check the line above the buttons reads **<A's name> has continued the game**.
24. On B, check the buttons are **Main menu** and **Play On**.
25. On A, click **Ready for New Year**.
26. On A, check the year stays at 3 and the bottom bar says it is waiting for B.
27. On B, click **Play On**.
28. On B, check the board reads **Year: 3**.
29. On B, click **Ready for New Year**.
30. On both machines, check the board reads **Year: 4**.

**Part 3 - leaving and coming back.**

31. On B, press **Escape**.
32. On B, click **LEAVE TO TITLE SCREEN**.
32a. On B, click **Leave**.
33. On A, check B's dot is gray.
34. On A, click **Ready for New Year**.
35. On A, check the board reads **Year: 5**.
36. On B, check **REJOIN GAME** is on the title screen.
37. On B, click **REJOIN GAME**.
38. On B, check the board reads **Year: 5** and B's money and stalks are as they were.

**Part 4 - one decision at a time.**

39. On A, press **Escape**.
39a. On A, click **LEAVE TO TITLE SCREEN**.
39b. On A, click **Leave**.
39c. On B, repeat steps 39 to 39b.
40. Repeat steps 1 to 10.
41. On A, click **Return to lobby**.
42. On B, check **Request to Play On** has gone and the rematch button reads **Return to lobby**.
43. On A, press **LEAVE**.
44. On B, click **Main menu**.

<a id="section-bo"></a>

### BO - Four yeehaws, the same one for everybody (decisions.md D333) — **passed 2026-12-04**

Two Steam accounts on two machines, **A** and **B**, with sound on. A hosts. Run on
locally exported builds containing D333. To check a checkout before exporting: the
folder `assets/audio/yeehaws/` holds four `.wav` files.

`test_networked_session.gd` checks both machines are handed the same clip. What only
this run can show is that the clips sound right: as loud as the volume preview, and
the same one on both machines.

1. On A, start the game.
2. On A, click **SETTINGS**.
3. On A, move the volume slider and let go.
4. On A, note how loud the preview clip is.
5. On A, click **HOST ONLINE**.
6. On A, click the **HOST ONLINE** button at the bottom right.
7. On B, start the game.
8. On B, click **JOIN GAME**.
9. On B, pick A's game from the list.
10. On B, press **READY**.
11. On A, press **START**.
12. On A, click **Can I Get a Yeehaw?**.
13. On B, click **Give Yeehaw**.
14. On both machines, check a yeehaw plays, about as loud as the preview in step 4.
15. On both machines, check it is the same yeehaw.
16. Repeat steps 12 to 15 seven more times.
17. Check more than one different yeehaw was heard across the eight.

<a id="section-bp"></a>

### BP - Margin events announced to everyone; the lobby row's labels (decisions.md D339)

Two machines, **A** and **B**, on locally exported builds containing D339. A hosts.
The year in review must be on (Settings), so the news shows when a year turns.

1. On A, start the game.
2. On A, click **HOST ONLINE**.
3. On A, set **Game** to **StalkleHeads**.
4. On A, check the **Margin** row's **Enable Margin Accounts** box is ticked.
5. On A, click the **HOST ONLINE** button at the bottom right.
6. On B, start the game.
7. On B, click **JOIN GAME**.
8. On B, check A's row reads "StalkleHeads", the years, "Start $" and the cash, and "Margin".
9. On B, pick A's game from the list.
10. On B, press **READY**.
11. On A, press **START**.
12. On A, click **MARGIN**.
13. On A, turn **Buy on margin** on.
14. On A, close the dialog.
15. On A, buy as many shares of one stalk as buying power allows.
16. On both machines, press **Ready for New Year** until A's side panel shows **MARGIN CALL**, or A is wiped out.
17. On B, in the year in review, check a **MARGIN CALLS** section names A with "Margin call", or "Wiped out" and "bankrupt".
18. On B, check there is no **YOUR MARGIN ACCOUNT** section.
19. On A, check the same **MARGIN CALLS** line is there, with **YOUR MARGIN ACCOUNT** below it.
20. If A was called: on both machines, press **Ready for New Year** once more without A selling.
21. On B, check **MARGIN CALLS** names A with "Forced sale", the stalk sold and the total.
22. On B, click the **MARKET** tab.
23. On B, scroll the right half down to the year in review.
24. On B, check the same lines are there, each split over two lines.
25. On A, leave the game.
26. On A, host a base game with loans on.
27. On B, open **JOIN GAME**.
28. On B, check A's row reads "Loans", not "Margin".


<a id="section-bq"></a>

### BQ - StalkleHeads: Company charts with text axes (decisions.md D338) — **passed 2026-12-04**

One machine, no Steam. Run on a locally exported build containing D338. To check a
checkout before exporting: the file `src/ui/chart_geometry.gd` contains
`TEXT_AXIS_GAP`.

The Company tab's charts now write their axes as characters, like the Industries
tab's BY YEAR chart. The plotted lines, candles and bars are unchanged.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Set **Years** to **10**.
5. Click **START**.
6. Press **Ready for New Year**, then click **Close** on the news. Repeat until the top bar reads Year 5.
7. Click **COMPANY**.
8. Scroll down until the chart buttons show.
9. Click **PRICE**.
10. Check the left side of the chart is a column of `|` characters, not a solid line.
11. Check the bottom is a `+` followed by a row of `-`, ending just after the last candle.
12. Check the bottom value sits left of the `+` with a clear gap between them.
13. Check the top value sits level with the top of the tallest candle.
14. Check the row of `-` is level with the line under **Total** in WHY THE PRICE MOVED.
15. Click **SALES**.
16. Repeat steps 10 to 14 for the bars.
17. Click **MARGIN**.
18. Repeat steps 10 to 14 for the line.
19. Click **PER SHARE**.
20. Repeat steps 10 to 14 for the bars.
21. Click **P/E**.
22. Repeat steps 10 to 14 for the two lines.
23. Click **MARKET**.
24. Check the index chart still has solid drawn axes.

<a id="section-br"></a>

### BR - StalkleHeads: side panel buttons span the panel (decisions.md D340) — **passed 2026-12-04**

One machine, no Steam. Run on a locally exported build containing D340. To check a
checkout before exporting: the file `src/ui/screens/stalkleheads/market_tabs.gd`
contains `D340`.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Press **Ready for New Year**.
6. Click **Close** on the news.
7. Check the left edge of **HOLDINGS** is level with the left edge of the panel below it.
8. Check the right edge of **DESK** is level with the right edge of the panel.
9. Click **COMPANY**.
10. Click **RANKINGS**.
11. Check steps 7 and 8 again for the panel that opens.

<a id="section-bs"></a>

### BS - The year's news scrolls when it is too long (decisions.md D342)

One machine, a locally exported build containing D342. Settings must have the
year's news on.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Check the **Margin** row's box reads **Enable Margin Accounts** and is ticked.
5. Click **START**.
6. Click **Close** on the news, if it is open.
7. Click **MARGIN** at the bottom left.
8. Tick **Buy on margin**.
9. Close the margin dialog.
10. On **EXCHANGE**, type the largest amount the box allows into one stalk's box.
11. Click that stalk's **BUY**.
12. Click **Ready for New Year**.
13. Check the news panel shows a **YOUR MARGIN ACCOUNT** section.
14. If the panel has no scroll bar on its right, click **Close**, then repeat steps 12 and 13 until one does.
15. Check "Breaking Market News!", "THE YEAR IN REVIEW" and the year number are at the top.
16. Check a bright green line is under them.
17. Scroll down with the mouse wheel.
18. Check the heading has not moved.
19. Check **Don't show again** and **Close** have not moved.
20. Check a bright green line sits between **YOUR MARGIN ACCOUNT** and the year's news item.
21. Drag the scroll bar back to the top.
22. Check the heading still has not moved.
23. Click **Close**.
24. Click **MARGIN**.
25. Repay as much as **REPAY** allows.
26. Close the margin dialog.
27. Click **Ready for New Year**.
28. If the panel has a scroll bar, click **Close**, then repeat step 27 until a panel has none.
29. Check no scroll bar shows.
30. Click on the panel's text.
31. Check the panel closes.

<a id="section-bt"></a>

### BT - HOLDINGS shows STALKS while owing (decisions.md D343) — **passed 2026-12-05**

One machine, a locally exported build containing D343.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Check the **Margin** row's box reads **Enable Margin Accounts** and is ticked.
5. Click **START**.
6. Click **Close** on the news, if it is open.
7. Check **HOLDINGS** shows **CASH**, **NET**, **BUYING POWER**, in that order, and no **STALKS**.
8. Click **MARGIN** at the bottom left.
9. Tick **Buy on margin**.
10. Close the margin dialog.
11. On **EXCHANGE**, type the largest amount the box allows into one stalk's box.
12. Click that stalk's **BUY**.
13. Check **HOLDINGS** shows **CASH**, **STALKS**, **MARGIN OWED**, **NET**, **EQUITY %**, **BUYING POWER**, in that order.
14. Check CASH plus STALKS minus MARGIN OWED equals NET.
15. Check NET divided by STALKS, as a percent with the decimals dropped, equals EQUITY %.
16. Hover the mouse over **EQUITY %**.
17. Check the tooltip starts "NET ÷ STALKS".
18. Hover the mouse over **STALKS**.
19. Check the tooltip reads "Your shares at today's prices."
20. Click **MARGIN**.
21. Check the dialog's **Stalks** figure equals the panel's **STALKS**.
22. Close the margin dialog.
23. Under **YOUR STALKS**, type the stalk's **HELD** number into its box.
24. Click its **SELL**.
25. Type the number **REPAY**'s box offers grayed into that box.
26. Click **PAY**.
27. Check **MARGIN OWED** is gone.
28. Check **STALKS** and **EQUITY %** are gone.

<a id="section-bu"></a>

### BU - The news panel's rule, columns, momentum and tooltip (decisions.md D344) — **passed 2026-12-05**

**Changed since by D396 (2026-12-11):** steps 7 and 9 no longer hold. The momentum is on a second line, under the move, with BERRY BONDS' rate under **Market P/E**. Section CH, steps 40 to 46, tests it.

One machine, a locally exported build containing D344. Settings must have the
year's news on.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **Close** on the news, if it is open.
6. Click **Ready for New Year**.
7. Check the market line reads **Year 2 momentum** followed by a percent.
8. Check **Market P/E**, the second industry column and the outliers' company names all start at the same left edge.
9. Check the momentum, the third industry column and the outliers' figures all start at the same left edge.
10. Check the mood (BULL!!! or bear...) has a space before **Market P/E**.
11. If the year's news has a headline in capitals with text under it, check a dark green line sits between them.
12. If the year's news is one block, check no line sits inside it.
13. Click **Close**.
14. Repeat steps 6 to 13 until steps 11 and 12 have each been seen once.
15. Hover the mouse over the figure at the right of **The desk piled into**.
16. Check the tooltip shows the whole figure, including any part cut off on the line.
17. Click **Close**.
18. Click **MARKET**.
19. Scroll the right half down to THE YEAR IN REVIEW.
20. Check its industries are in two columns with a space between each move and the next name.
21. Hover the mouse over the line under **The desk piled into**, at its right end.
22. Check the tooltip shows the whole figure. (Since D345, a figure that is not cut off has no tooltip.)

<a id="section-bv"></a>

### BV - The year in review's companies open their page (decisions.md D345) — **passed 2026-12-05**

One machine, a locally exported build containing D345. Settings must have the
year's news on.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **Close** on the news, if it is open.
6. Click **Ready for New Year**.
7. Check the company names beside **Biggest profit growth**, **Biggest margin decline**, **Biggest dividend cut** and **The desk piled into** are underlined.
8. Hover the mouse over the company beside **Biggest profit growth**.
9. Check the pointer is a hand.
10. Hover the mouse over the figure at the right of the same line (for example **Profit +53%**).
11. Check no tooltip appears.
12. Click the company beside **Biggest profit growth**.
13. Check the news closed and the **COMPANY** tab shows that company.
14. Click **MARKET**.
15. Scroll the right half down to THE YEAR IN REVIEW.
16. Click the underlined company under **Biggest margin decline**.
17. Check the **COMPANY** tab shows that company.
18. Click **MARKET**.
19. Hover the mouse over the figure under **The desk piled into**.
20. If the figure ends in "...", check the tooltip shows it whole.
21. If it does not, check no tooltip appears.

<a id="section-bw"></a>

### BW - News chains: the Plays Once checkbox (decisions.md D347) — **passed 2026-12-05**

In the Godot editor. No game run. The chain rules themselves (a follower once per
run, a start held until its story ends, the bag) cannot be seen reliably in a few
years of play, so they are covered by `test_chain_rules.gd`; this checks the one
thing a person uses. Part 2 undoes the change, so nothing is left to save.

**Part 1: the checkbox**

1. Open the project in the Godot editor.
2. Click **News Flow** at the top of the editor, beside **2D**, **3D**, **Script** and **AssetLib**.
3. In the item list on the left, type `mkt_bear_down_2` in the search box.
4. Click **mkt_bear_down_2** in the list.
5. Check the details panel on the right shows a **Plays Once** row with an unticked checkbox.
6. Tick the **Plays Once** checkbox.
7. Check the checkbox stays ticked.
8. Click **mkt_bear_crash_2** on the chart.
9. Check its **Plays Once** checkbox is unticked.
10. Click **mkt_bear_down_2** on the chart.
11. Check its **Plays Once** checkbox is still ticked.

**Part 2: undo**

12. Press **Ctrl+Z**.
13. Check the **Plays Once** checkbox of **mkt_bear_down_2** is unticked.
14. Close the editor. If it asks to save, click **Don't Save**.

<a id="section-bx"></a>

### BX - News Flow: the Update report button (decisions.md D348)

In the Godot editor. No game run. The counting is covered by
`test_content_coverage.gd` and the button by `test_news_flow_chart_ui.gd`; this
checks the one thing the tests cannot: the page opening in your browser.

1. Open the project in the Godot editor.
2. Click **News Flow** at the top of the editor.
3. Check the toolbar has an **Update report** button to the right of **Save**.
4. Click **Update report**.
5. Check the page opens in your web browser after a second or two.
6. Check the status line in the toolbar starts **Content coverage:** and gives
   the same totals as the top of the page.
7. Click **Update report** again.
8. Check no second browser tab opens.
9. Check the status line ends **Refresh the report page to see it.**
10. Close the editor.

<a id="section-by"></a>

### BY - The remote news editor, first run on GitHub (decisions.md D356, D357, D358, D360, D361, D362)

After the one-time setup in development.md, "Writing news from a phone". On
the phone, then on the PC. Checks what no local test could: GitHub's side.

1. On the phone, open the page and paste the token, leaving **Remember on this device** unticked.
2. Tap **Sign in**.
3. Close the tab, then open the page again.
4. Check it asks for the token again.
5. Sign in again.
6. Check the grid shows, and the companies list matches the game's.
7. Pick a company and tap a red **missing** cell in **Whisper · next year's outcome**.
8. Tap **Write this line**.
9. Type a whisper and tap **Save to send later**.
10. Check the cell now reads **1 ready**, in blue.
11. Tap another missing cell, write a line, and save it.
12. Tap **Sync**.
13. Check **Ready to send (2)** lists both.
14. Tap **Send all (2)**.
15. Check the page shows **Writing and checking in Godot**.
16. Wait until it shows **Committed to main** (a few minutes).
17. Check both lines have a tick and an id ending `_p1` or similar.
18. Tap **Back to sync**, then **Coverage**.
19. Check both cells now read **✓ 1**.
20. On the PC, close Godot.
21. In PowerShell, in the project folder, run `powershell -ExecutionPolicy Bypass -File .\tools\news_inbox\pull.ps1`.
22. Check it lists one commit, **News (phone): 2 line(s)**.
23. Open the project in the Godot editor.
24. Click **News Flow** at the top of the editor.
25. Check both lines are there.
26. Click **File away inbox**.
27. Check the status line says it filed away 2 lines.
28. Click **Save**.
29. Run `git status` in PowerShell.
30. Check only `news_inbox.tres` and the whisper's own book changed.
31. Close the editor.

Editing a filed line (D360):

32. On the phone, tap ⟳ at the top.
33. Pick a company and tap a green **✓** cell.
34. Check the sheet shows the line's words, id and book.
35. Tap **Edit** beside the line.
36. Check the form names the line's own book, not `news_inbox.tres`.
37. Change a word and tap **Save to send later**.
38. Tap **Sync**, then **Send all (1)**.
39. Wait until it shows **Committed to main**.
40. On the PC, run `pull.ps1` with Godot closed.
41. Check it lists the line as `<id> (<book>)` under the commit.
42. Open the project, click **News Flow**, and check the line has the new word.
43. On the phone, without tapping ⟳, tap the same cell and **Edit** the same line again.
44. Change another word, save, and **Send all**.
45. Check it is committed (the page's copy was current, so it is not refused).
46. On the PC, change the same line's text in the News Flow tab, **Save**, commit, and run `git push`.
47. On the phone, without tapping ⟳, edit the same line once more and **Send all**.
48. Check it is refused with **was changed after this page loaded it**.
49. Tap ⟳, then **Edit** the line again.
50. Check the form shows the PC's words.

A paired line (D361):

51. On the phone, pick a company whose **Market news · market move** row has a ✓ cell.
52. Tap the cell below it in **Company news · paired with market move**.
53. Check it offers **Write a line paired with "…"** naming that market line.
54. Tap it.
55. Check the form shows the market line, and a pill **Same year as** its id.
56. Write the line, save, and **Send all**.
57. Wait until it shows **Committed to main**.
58. Tap ⟳, then check the paired cell now reads **✓ 1**.
59. Tap that cell again.
60. Check it no longer offers the same market line.

The coverage report on the web (D362). *Steps 61-65 are replaced by section
BZ (D366): there is no Report link any more.* After the merge is pushed:

61. On the phone, send one line, and wait until it shows **Committed to main**.
62. On GitHub, click the **Actions** tab, and check a **News page** run started by itself after that **News inbox** run, and passed.
63. On the phone, open the page and tap ⟳.
64. Tap **Report** (top right).
65. Check the coverage report opens in a new tab, with a date at the top from that run.

The launcher (D362), on the PC:

66. Make the desktop shortcut (development.md, "Opening the project with the launcher").
67. Close Godot if it has this project open.
68. Double-click the shortcut.
69. Check a window titled **Pick Godot_v4.7.2-stable_win64.exe** opens.
70. Pick **Godot_v4.7.2-stable_win64.exe** in the Godot folder and click **Open**.
71. Check the black window says it saved the path, then shows what `pull.ps1` said.
72. Check the Godot editor opens on this project, with no project list first.
73. Close the editor.
74. Open Godot on a different project (or open the project list alone).
75. Double-click the shortcut again.
76. Check it asks nothing about Godot, pulls, and opens this project beside the other one.
77. Double-click the shortcut once more, with this project still open.
78. Check it says **Godot already has this project open** and opens nothing.

<a id="section-bz"></a>

### BZ - The phone news page is the coverage report (decisions.md D366, D367) — **passed 2026-12-06**

After the merge is pushed to `main`:

1. On GitHub, click the **Actions** tab.
2. Wait for the **News inbox** run started by the push to pass.
3. Wait for the **News page** run started by the push to pass.
4. On the phone, open the news page.
5. Tap ⟳ at the top right.
6. Check there is no **Report** link at the top.
7. Check the Coverage tab starts with a percentage, a bar and `<written> / <required> · <pending> pending`.
8. Tap the percentage.
9. Check a table opens listing each kind with Written, Required and Pending.
10. Check its numbers match `content_coverage.html` on the PC after **Update report**, when nothing is waiting to be pulled.
11. Scroll to the bottom and tap **Every company**.
12. Check a table of every company opens, under its industry.
13. Tap the row for **BoobTube**.
14. Check the page scrolls up and the grid shows BoobTube.
15. Tap **Every company** again if it closed, then tap the **Technology** industry row.
16. Check the grid shows the Technology industry.
17. Tap **Other**.
18. Check **Desk-trader chat replies** lists each role with a count.
19. Open `https://<owner>.github.io/<repository>/content_coverage.html`.
20. Check it is not found.

Sorting Every company (D367):

21. On the Coverage tab, tap **Every company** to open it.
22. Tap the column name **Market news · market move**.
23. Check a ▼ appears beside it, the industry rows are gone, and the company with the most written in that column is first.
24. Tap the same column name again.
25. Check the ▼ becomes ▲ and the companies with the fewest are first.
26. Tap it a third time.
27. Check the arrow is gone and the companies are back under their industries.
28. Tap **Total**, then tap the first company's row.
29. Check the grid above shows that company.

<a id="section-ca"></a>

### CA - A new market line starts with its move's amount (decisions.md D369)

After the merge is pushed to `main`, on the phone:

1. Open the news page and tap ⟳ at the top right.
2. On the Coverage tab, pick a company with a missing cell in **Market news · market move**.
3. Tap a missing **Crash** cell in that row.
4. Tap **Write this line**.
5. Check **Effect amount** shows -10.
6. Check the pills at the top of the form show no amount.
7. Close the form, then do steps 3-5 for a **Surge** cell and check it shows 15.
8. In that form, tap **−** twice.
9. Check the amount shows 13.
10. Type a headline and tap **Save to send later**.
11. Tap **Sync**, then **Send all**.
12. Wait until it shows **Committed to main**.
13. Tap ⟳, open that cell again, and check the line shows amount 13.

For D370, a form started before D369 (such as **GinkgoPals · Market news · its own move · Down**):

14. Open that form.
15. Check **Effect amount** shows -5, not 0, and the headline you typed is still there.
16. On the Sync tab, open each line saved before 2026-12-08 and check its amount before **Send all**.

<a id="section-cb"></a>

### CB - StalkleHeads tables, the side panel and the bars (decisions.md D371)

One machine, no Steam, a build containing D371. To check a checkout: the file
`src/ui/widgets/sort_mark.gd` exists.

**Every step passed on 2026-12-09**, as the owner reported.

The **sort mark** is a small white triangle after a heading's caption. A
**heading line** is the framed line of captions at the top of a table.

**EXCHANGE**

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **Close** on the news, if it is open.
6. Check the year at the top left is in larger text than the rest of the bar.
7. Check each line in the top bar's dividers stands over a divider in the bottom bar.
8. Check company lines start at **SYM** with no empty gap before the ticker.
9. Check each industry heading starts with **-**.
10. Click **PRICE**.
11. Check a white triangle shows after **PRICE** and no heading moved.
12. Click **PRICE** again.
13. Check the triangle points the other way.

**HOLDINGS**

14. Buy 5 shares of the last company on the board.
15. Buy 3 shares of the first company on the board.
16. Buy 9 shares of a company in the middle of the board.
17. Check the side panel lists them in that order: last, first, middle.
18. Check the list has a heading line reading **SYM** and **HELD**, with an icon in the first cell.
19. Check no line has a move mark yet.
20. Click **Ready for New Year**.
21. Click **Close** on the news, if it is open.
22. Check each holding now starts with a mark: a triangle or a bar.
23. Check a green mark points up and a red mark points down.
24. Hover one holding and check the move in its tooltip agrees with its mark.
25. Click **HELD** in the holdings heading.
26. Check the holdings are listed 9, 5, 3.
27. Click **HELD** again.
28. Check the holdings are listed 3, 5, 9.
29. Click **HELD** a third time.
30. Check the holdings are back in the order bought.
31. Click the icon in the first heading cell.
32. Check the icon is replaced by the small white triangle and the biggest riser is first.
33. Click **RANKINGS**.
34. Check the side panel did not change width.
35. Check the heading line reads **PLAYER**, **NET WORTH**, **READY**.
36. Click **DESK**.
37. Check the side panel did not change width.
38. Check **THE DESK** has a heading line reading **STRATEGY** and **RETURN**.
39. Check its lines are striped: every other line shaded, a dark line under each.
40. Click **RETURN**.
41. Check the largest return is first.
42. Check **SHORT INTEREST**, when it lists anything, has a heading line reading **SYM** and **SHORT**.

**INDUSTRIES**

43. Click the **INDUSTRIES** tab.
44. Check the table's lines are striped.
45. Check **MARKET SHARE** is one heading over both the percentage and the bar, with no line between them.
46. Click an industry.
47. Check its line becomes a solid band and its text did not move sideways.
48. Click **THIS YR**.
49. Check the industries are listed largest move first, with the triangle after **THIS YR**.
50. Check the list under **WITHIN THE INDUSTRY** has a heading line.

**COMPANY and MUSIC**

51. Click the **COMPANY** tab.
52. Click **COMPANIES**.
53. Check the list's heading line stands exactly over its columns.
54. Click a company in the list.
55. Scroll down to **NPC ACTIVITY**.
56. Click **TRADER**, if the table lists anybody.
57. Check the traders are listed A to Z.
58. Click the **MUSIC** tab.
59. Check the track list has a heading line reading **TRACK** and **LENGTH**.
60. Check its lines are striped.
61. Check **LENGTH** ends where the times end.

**The base game is unchanged**

62. Press **Esc**, then click **LEAVE TO TITLE SCREEN**.
63. Click **SINGLE PLAYER**.
64. Set **Game** to **Stalks Stalks Stalks**.
65. Click **START**.
66. Check the top bar, the three boards and the bottom bar look as they did before.

<a id="section-cc"></a>

### CC - Fixes from the first run of CB (decisions.md D372)

One machine, no Steam, a build containing D372.

**Every step passed on 2026-12-09**, as the owner reported.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **Close** on the news, if it is open.
6. Check the icon at the left of the **YOUR STALKS** heading line does not touch the line under it.
7. Check the **SELL** button of each row on the left ends just short of the scroll bar, with no wider gap than above or below the button.
8. Buy shares in three companies.
9. Click **Ready for New Year**.
10. Check the news panel has a bright green line under the industries, then the title **STALKS IN FOCUS**.
11. Check the lines under that title are striped, and the industry lines are not.
12. Check each of those lines reads straight through: a caption ending in a colon, a company name, then a figure.
13. Click **Close**.
14. Click the icon at the left of the **YOUR STALKS** heading line.
15. Check the icon is gone and a small white triangle is in its place.
16. Click the same cell twice more.
17. Check the icon is back.
18. Click the **COMPANY** tab.
19. Scroll down until **WHY THE PRICE MOVED** shows whole.
20. Check its lines are striped.
21. Check **Total** starts under **Flow**, with a line between them.
22. Click the **MESSAGES** tab.
23. Check the left edge of the list of names is directly above the left edge of the **Ready for New Year** box.

<a id="section-cd"></a>

### CD - The COMPANIES list and the Market tab's year in review (decisions.md D373, D375)

One machine, no Steam, a build containing D375.

**Every step passed on 2026-12-09**, as the owner reported.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Tick **Enable Margin Accounts** in the **Margin** row, if it is not ticked.
5. Click **START**.
6. Click **Close** on the news, if it is open.
7. Click the **COMPANY** tab.
8. Click **COMPANIES**.
9. Check every other line of the list is shaded, and the company shown on the tab is a solid band.
10. Click the **NAME** heading of the list.
11. Check every other line is still shaded.
12. Click **Ready for New Year**.
13. Click **Close** on the news.
14. Click the **MARKET** tab.
15. Scroll the right half down to **THE YEAR IN REVIEW**.
16. Check each company's figure starts two spaces after its name, with no wide gap.
17. Find a line whose company name ends in "…", if there is one.
18. Hold the pointer over that name.
19. Check a tooltip shows the whole name.
20. Check there is one dark line under the last of those lines.
21. Borrow on margin until a year ends with a margin call or a forced sale.
22. Click the **MARKET** tab.
23. Scroll the right half down to **MARGIN CALLS**.
24. Check there is one line above **MARGIN CALLS**, the bright one, and no dark line over it.

<a id="section-ce"></a>

### CE - The margin dialogs (decisions.md D376)

One machine, no Steam, a build containing D376.

**Every step passed on 2026-12-09**, as the owner reported.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Tick **Enable Margin Accounts** in the **Margin** row, if it is not ticked.
5. Click **START**.
6. Click **Close** on the news, if it is open.
7. Click **MARGIN**, bottom left.
8. Check the eight figures on the left (**Owed** to **Fall to before wipe-out**) have every other line shaded, with a thin line under each.
9. Click **Close**.
10. Tick **Buy on margin**.
11. Buy more of one company than your cash covers.
12. Check the question is as tall as its words, with **Go back** and **Buy on margin** right under it.
13. Click **Buy on margin**.
14. Keep borrowing and clicking **Ready for New Year** until a year ends in a wipe-out.
15. Check **Close** on **YOU WERE WIPED OUT** is in the middle of the panel.
16. Check the holdings in the table have every other line shaded.
17. Check a bright green line, with space around it, sits between the last holding and **Cash**.
18. Check the table is narrow, with no wide gaps between its columns (D377).
19. Check each of **Year start**, **Year end** and **Change** ends exactly above the figures under it.
20. If any figure in the table ends in a letter (such as **$24.3M**), hold the mouse over it.
21. Check a hover shows the whole figure (D378).
22. If any figure in the words above the table ends in a letter, hold the mouse over the words.
23. Check a hover shows the same words with every figure whole.

If a year on the way starts with a **SOLD FOR THE MARGIN CALL** panel, check
its list of sales and its **Total** are centered, as the list under the
**Ready for New Year** question was.

The full states (twenty holdings wiped out, twenty sold for a call) are hard
to reach by hand. They are checked by `tests/unit/test_margin_dialogs_fit.gd`
and can be looked at with the render tool; from the project root, with
`<godot>` as the console executable (docs/development.md):

```
<godot> --path . res://tools/stalkleheads_shot.tscn -- --panels <folder> --stress
```

Figures too long for the wipe-out report's columns (D377) cannot be reached by
hand either. `--huge` in place of `--stress` renders three holdings of 69
billion shares, where they read "x69.0B" and "$5.93T" (D378).

<a id="section-cf"></a>

### CF - The news panel's foot (decisions.md D379)

One machine, no Steam, a build containing D379.

**Every step passed on 2026-12-09**, as the owner reported.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **Close** on the news, if it is open.
6. Click **Ready for New Year**.
7. Check **Breaking Market News!** opens with **THE YEAR IN REVIEW**.
8. Check a thin dark line sits between the last line of news and **Don't show again**.
9. Check there is no empty band between the news and that line.
10. Click **Close**.
11. Click the headline in the top strip.
12. Check the panel opens looking the same as in steps 8 and 9.
13. Click **Close**.
14. Start a new game with **Game** set to the base game.
15. Check its news panel has no line above **Don't show again** and looks as it did before.

<a id="section-cg"></a>

### CG - The base game's top and bottom bars and its rankings heading (decisions.md D381, D382)

One machine, no Steam, a build containing D382.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to the base game.
4. Tick **Loans**.
5. Click **START**.
6. Check the year, top left, is in a box of its own and reads **Year: 0/10** in smaller text than before.
7. Check the bottom bar is three framed boxes: one on the left, a wide one in the middle, one on the right.
8. Check the left box is as wide as the year box above it.
9. Check the right box, with **Ready for New Year**, is as wide as the **Can I Get a Yeehaw?** box above it.
10. Click **Ready for New Year**.
11. Check the year box did not change width.
12. Click **LOANS** in the bottom-left box.
13. Borrow any amount.
14. Check the loan button and its line under it stay inside the bottom-left box.
15. Start a new game with **Loans** not ticked.
16. Check the bottom-left box is there and empty.
17. Check the heading under **Player Rankings** reads **PLAYER**, then a gap, then **NETWORTH**, then **READY**.
18. Check **READY** stands over the red square on your line.
19. Start a new game with **Game** set to **StalkleHeads**.
20. Check its top and bottom bars look as they did before.

<a id="section-ch"></a>

### CH - The market tide, the bond's rate and "dollars" (decisions.md D387, D388, D389)

One machine, no Steam, a build containing D389.

What this checks: the bond's rate starts at 3, moves between 1 and 5 from
year to year, is paid as shown, and reads the same in the three places it
appears. The market tide itself has no screen of its own; the rate is how it
shows.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Click **Close** on the news, if it is open.
6. Scroll the **EXCHANGE** board to the bottom, to **INDEX AND BOND**.
7. Check the **BERRY** row's **DIV** reads **3.0**.
8. Hover over the **DIV** heading.
9. Check the tooltip says "dollars", not "coins".
10. Click **MARKET**.
11. Check the **BERRY BONDS** line reads **3.0%**.
12. Hover over the words **BERRY BONDS** on the **MARKET** tab.
13. Check the tooltip says the rate is lower when the market is high and higher when the market is low.
14. Click **EXCHANGE**.
15. Buy 10 of **BERRY** and nothing else.
16. Write down your **CASH** and the **BERRY** row's **DIV**.
17. Click **Ready for New Year**.
18. Click **Close** on the news.
19. Check **CASH** rose by exactly 10 times the DIV you wrote down, with any fraction of a dollar dropped (10 at 3.0 is 30; 10 at 2.7 is 27).
20. Check the **BERRY** row's **PRICE** is still **100**.
21. Click **MARKET**.
22. Check the **BERRY BONDS** percent is the same number as the **BERRY** row's **DIV** now.
23. Repeat steps 14 and 16 to 22 for five more years.
24. Check the **DIV** was never under **1.0** or over **5.0**.
25. Check the **DIV** changed in at least one of those years.
26. Check that after a year in which most companies fell, the **DIV** went up or stayed, and after a year in which most rose, it went down or stayed.
27. Click **COMPANY**.
28. Scroll to the line under the earnings table that starts **Earnings yield**.
29. Check it ends **against BERRY BONDS at** and a percent, and that percent is the same as the **BERRY BONDS** line on the **MARKET** tab.
29a. Hover over that line.
29b. Check the tooltip's second sentence starts "Above BERRY BONDS' rate,".
30. Hover over **Multiple** under **WHY THE PRICE MOVED**.
31. Check the tooltip lists "momentum" and "BERRY BONDS' rate" and says "each dollar of earnings".
32. Click **MARKET**.
33. Check the **Market P/E** line has a signed figure after the P/E, such as **-2.2**, or a gray dash.
34. Check that figure is green when it starts with **+** and red when it starts with **-**.
35. Check the **BERRY BONDS** line has the same kind of figure after the percent.
36. Check that figure is this year's **BERRY BONDS** less the **DIV** you wrote down for the year before (3.0 then 3.6% reads **+0.6**).
37. Check the five lines under **THE MARKET** each have a dark line under them.
38. Check the second and fourth lines (**Index level**, **Breadth**) are shaded.
39. Check the **BERRY BONDS** line ends with **FROM DIE HARD**.
40. Scroll the right half of the **MARKET** tab down to **THE YEAR IN REVIEW**.
41. Check the line under that title reads **Year** and next year's number, then **momentum** and a percent.
42. Check the section has no line starting **The Market:** and none with **Market P/E**.
43. Click the year's news in the top strip.
44. Check the line under **The Market:** starts **Year** and next year's number, then **Momentum** and a percent.
45. Check that line ends **BERRY BONDS**, last year's rate, **->**, and this year's rate.
46. Check this year's rate there is the same as the **BERRY BONDS** line on the **MARKET** tab.
47. Click **Close**.
48. Click **MARKET**.
49. Hover over the words **BERRY BONDS** at the start of the table's last line.
50. Check the tooltip starts "The rate BERRY BONDS pays this year: the safe return."
51. Scroll the right half of the **MARKET** tab to **THIS YEAR'S NEWS**.
52. Check the headline under that title is red.
53. If there is text under the headline, check it is white.
54. If a line under that says a company or an industry **increased by** a number, check it is green.
55. If a line under that says a company or an industry **fell by** a number, check it is red.
56. Click the year's news in the top strip.
57. Check the headline in the popup is red.
58. If there is text under the headline, check it is white.
59. Check each line that says **increased by** is green and each that says **fell by** is red.
60. Click **Close**.
61. Click **Ready for New Year** until the top strip's second line has two effects with **;** between them. This needs a short squeeze and can take several years, or not happen in a match.
62. Check each effect on that line is green if it says **increased by** and red if it says **fell by**.
63. Click **MARKET** and scroll the right half to **THIS YEAR'S NEWS**.
64. If a line starts **EVENT: short squeeze**, check it is green.
65. Check a line starting **Short squeeze over:** is red.
66. Check a line starting **Short squeeze holds:** is green if it says **increased by** and red if it says **fell by**.
67. Click **EXCHANGE**.
68. Hover over the heading **DIV**.
69. Check the tooltip reads "Dividend: dollars paid per share at the end of last year. For BERRY BONDS, what it pays at the end of this year." and then "Click to sort, within each industry."
70. Click **MARKET**.
71. Hover over the words **BERRY BONDS** at the start of the table's last line.
72. Check the tooltip ends "higher when the market is low." and says nothing about earnings yield.
73. Click the year's news in the top strip.
74. Hover over **Momentum** on the line under **The Market:**.
75. Check the tooltip ends "up after a rise, down after a fall." and does not mention BERRY BONDS.
76. Click **Close**.
77. Click **COMPANY**.
78. Scroll down to **NEWS**.
79. Check the line under **EARNINGS** has a figure in brackets after "expected", such as "far worse than expected (-25%)" or "as expected (+5%)".
80. Click the **>** button at the top right until the label beside the industry name starts **DISTRESS**. If no company is in distress, play another year and look again.
81. Hover over that **DISTRESS** label.
82. Check the tooltip ends "In distress a company loses revenue every year, worth 3 dollars of its share price. A company can recover and get out of distress."
83. Scroll down to **NEWS**.
84. Check the **EARNINGS** line ends "The company is in distress and losing revenue." (it shows from the year after the company entered distress).
85. Click **>** until the label does not start **DISTRESS**.
86. Hover over that label.
87. Check the tooltip ends "It can change once a year." and says nothing about distress.

#### What a failure here means

- **Step 19 off by more than the dropped fraction**: the year paid a rate other than the one shown before it. Write down the two DIV figures and both cash figures.
- **Step 22 or 29 disagreeing**: the three places are not reading the same rate.
- **Step 25 never changing in six years**: possible but rare; play four more years before reporting it.
- **Step 36 not the difference**: write down both rates and the figure shown.
- **Step 26 going the wrong way**: write down the year and the top strip's bull or bear line. One year can mislead, since the rate follows the tide and not the index; report it only if it happens twice.

<a id="section-ci"></a>

### CI - The BERRY BONDS page (decisions.md D403)

1. Start a StalkleHeads match of 10 years.
2. Click **COMPANY**.
3. Click **COMPANIES**.
4. Click **BERRY BONDS FROM DIE HARD** in the list.
5. Check there are two buttons under the description, **TABLE** and **RATE**, and under them a grid headed **BERRY BONDS** with the lines **Rate** and **Paid/stalk** and no year columns.
6. Check **THE RATE** on the right shows a figure beside **This year** only, and under the three lines the sentence "It is lower when the market is high and higher when the market is low."
7. Click **RATE**.
8. Check it reads "Charts start once a year has been played." and nothing below it moved.
9. Click **TABLE**.
10. Play three years.
11. Open the **BERRY BONDS** page again.
12. Check the grid has the columns **Year 1**, **Year 2** and **Year 3**, each with a rate such as **3.0%** and the same figure without the percent sign under it.
13. Check **Last year** on the right is the rate under **Year 3**, and **Change** is **This year** less **Last year**, green if up and red if down.
14. Click **MARKET**.
15. Check the figure beside **BERRY BONDS** at the foot of THE MARKET table is the page's **This year** figure.
16. Click **COMPANY**.
17. Click **RATE**.
18. Check a line chart shows three points, and resting the mouse on a point names its year and rate.
19. Click **>** at the top right.
20. Check the page shows a company with its **TABLE**, **PRICE**, **SALES**, **MARGIN**, **PER SHARE** and **P/E** buttons, no **RATE** button, the **EARNINGS** grid and **WHY THE PRICE MOVED** with its seven lines.
21. Click **<**.
22. Check the BERRY BONDS page shows its **RATE** chart again.

<a id="section-cj"></a>

### CJ - A failed company's page (decisions.md D405)

A company fails in most matches, but not in a set year. Play until the bar
under the screen says **Bankrupt:** and a company's name.

1. Start a StalkleHeads match of 10 years.
2. Click **Ready for New Year** until the bar under the screen reads **Bankrupt:** and a company's name.
3. Click **COMPANY**.
4. Click **COMPANIES**.
5. Click the bankrupt company in the list.
6. Check the name at the top reads the company's name, then **- BANKRUPT**, in red.
7. Check there is no **BUY**, no **SELL** and no amount box on the line under it, and **HELD 0** is still there.
8. Check the last column of the **EARNINGS** table is this year, with **Price** 0.
9. Check the line under **WHY THE PRICE MOVED** reads a price, then **-> 0**, then **-100%**, and no figure on it is below 0.
10. Check **Total** is the first price with a minus sign.
11. Scroll down to **NEWS**.
12. Check the line under **EARNINGS** reads the company's name, then **has gone bankrupt.**
13. Click **Ready for New Year**.
14. Open the bankrupt company's page again.
15. Check the table's last column is still the year it failed, and **WHY THE PRICE MOVED** shows the same figures as before.
16. Click **PRICE**.
17. Check the chart ends at the year the company failed.
18. Click **TABLE**.
19. Click **>** at the top right until a company that is not bankrupt shows.
20. Check its name is green, with no **- BANKRUPT**, and it has **BUY** and **SELL**.

<a id="section-ck"></a>

### CK - The My Mutuals page (decisions.md D406)

1. Start a StalkleHeads match of 10 years.
2. Click **COMPANY**.
3. Click **COMPANIES**.
4. Click **My Mutuals and Me Inc.** in the list.
5. Check there are two buttons under the description, **TABLE** and **PRICE**, and under them a grid headed **MY MUTUALS** with the lines **Price**, **Change** and **Dividend**.
6. Check the grid has one column, **Year 0**, with a price and nothing under it.
7. Check **THE PRICE** on the right shows a figure beside **This year** only, and a sentence about every company on the exchange under the three lines.
8. Scroll down to **COMPANIES IN THE FUND**.
9. Check it has the headings **SYM**, **SHARE** and **PRICE**, and a line for every company, each with a ticker, a percentage and a price.
10. Check the percentages go from largest at the top to smallest at the bottom.
11. Rest the mouse on a ticker.
12. Check the tooltip is the company's full name.
13. Play three years.
14. Open the **My Mutuals and Me Inc.** page again.
15. Check the grid has the columns **Year 0** to **Year 3**, and from **Year 1** each has a price, a percentage with a sign, and a dividend.
16. Check **Last year** on the right is the price under **Year 2**, **This year** is the price under **Year 3**, and **Change** is the percentage under **Year 3**, green if up and red if down.
17. Click **PRICE**.
18. Check a line chart shows four points, years 0 to 3.
19. Click **MARKET**.
20. Check **INDEX, BY YEAR** is the same line (the same shape always; after the fund has split, the index's numbers are twice the fund's, decisions.md D410).
21. Click **COMPANY**.
22. Click **>** at the top right until a company shows.
23. Check it has its six buttons, the **EARNINGS** grid and **WHY THE PRICE MOVED**, and no **COMPANIES IN THE FUND**.

<a id="section-cl"></a>

### CL - NPC ACTIVITY on the fund's page and the bond's (decisions.md D407)

1. Start a StalkleHeads match of 10 years.
2. Click **COMPANY**.
3. Click **COMPANIES**.
4. Click **My Mutuals and Me Inc.** in the list.
5. Scroll down to **NPC ACTIVITY, LAST YEAR**.
6. Check the word **None** is under it.
7. Play one year.
8. Open the **My Mutuals and Me Inc.** page again.
9. Scroll down to **NPC ACTIVITY, LAST YEAR**.
10. Check it has the headings **TRADER**, **LAST YEAR** and **NOW**, and a line for each trader named **Indexer**, with a faint line of chatter under each.
11. Click **NOW**.
12. Check the lines reorder by the number under **NOW**.
13. Play years until the top left box says **bear**.
14. Click **COMPANIES**.
15. Click **BERRY BONDS FROM DIE HARD** in the list.
16. Scroll down to **NPC ACTIVITY, LAST YEAR**.
17. Check it lists the traders named **Panic**.
18. Play years until the top left box says **bull**.
19. Open the **BERRY BONDS FROM DIE HARD** page again.
20. Check **NPC ACTIVITY, LAST YEAR** says **None**.

<a id="section-cm"></a>

### CM - Sorting the companies in the fund (decisions.md D408)

1. Start a StalkleHeads match of 10 years.
2. Play three years.
3. Click **COMPANY**.
4. Click **COMPANIES**.
5. Click **My Mutuals and Me Inc.** in the list.
6. Scroll down to **COMPANIES IN THE FUND**.
7. Check **SHARE** is brighter than the other two headings and has a small arrow pointing down beside it, and the percentages go from largest to smallest.
8. Rest the mouse on **SHARE**.
9. Check the tooltip ends with **Click to sort.**
10. Click **SHARE**.
11. Check the arrow points up and the percentages go from smallest to largest.
12. Click **SYM**.
13. Check the arrow is beside **SYM** and the tickers go from A to Z.
14. Click **SYM**.
15. Check the tickers go from Z to A.
16. Click **PRICE**.
17. Check the arrow is beside **PRICE** and the prices go from largest to smallest.
18. Click **>** at the top right.
19. Click **<** at the top left.
20. Check the list is still sorted by **PRICE**.

<a id="section-cn"></a>

### CN - The fund's page in a year its price splits (decisions.md D409)

The fund splits when its price ends a year above 300, which needs several
strong years; not every match has one. Skip this section in a match where
step 2 never comes.

1. Start a StalkleHeads match of 10 years.
2. Play years until the bottom middle box lists **My Mutuals and Me Inc.** after **Split:**.
3. Click **COMPANY**.
4. Click **COMPANIES**.
5. Click **My Mutuals and Me Inc.** in the list.
6. Check **^split** is under the newest year's column of the grid.
7. Check **This year** on the right is above 300, and about twice the newest **Price** in the grid.
8. Check **Change** on the right is green, with a plus sign.
9. Click **PRICE**.
10. Check the line rises into its last point and does not fall.
11. Rest the mouse on the last point.
12. Check the tooltip gives the grid's newest **Price** and the line **Split this year**.
13. Rest the mouse on the **PRICE** button.
14. Check the tooltip ends with **Adjusted for splits.**
15. Play one year.
16. Open the **My Mutuals and Me Inc.** page again.
17. Check **Last year** on the right is the price that was under the split year in the grid.

<a id="section-co"></a>

### CO - The market index does not split (decisions.md D410)

Needs the same match as section CN: one where My Mutuals and Me Inc. splits.
Skip this section in a match where step 2 never comes.

1. Start a StalkleHeads match of 10 years.
2. Play years until the bottom middle box lists **My Mutuals and Me Inc.** after **Split:**.
3. Click **MARKET**.
4. Check **Index level** shows a number above 300.
5. Check the percentage at the top left, under the year, is the same as the percentage on the **Index level** line.
6. Check **INDEX, BY YEAR** rises to its last point and does not fall.
7. Rest the pointer on the last point of the chart.
8. Check the tooltip's **Index** is the number on the **Index level** line, or one more.
9. Click **EXCHANGE**.
10. Check the price of **My Mutuals and Me Inc.** is about half the index level from step 4.
11. Click **Ready for New Year**.
12. Click **MARKET**.
13. Check **Index level** moved from the number in step 4 by the change shown beside it, and was not halved.
14. Check **INDEX, BY YEAR** has one more point and no sudden fall to half.

<a id="section-cp"></a>

### CP - WHY THE PRICE MOVED adds up in a squeeze year (decisions.md D412)

Needs a year with a short squeeze. Skip this section in a match where step 3
never comes.

1. Start a StalkleHeads match of 10 years.
2. Click **DESK**.
3. Click **Ready for New Year** until the desk's short interest list shows **SQUEEZED** beside a company.
4. Read that company's name.
5. Click **COMPANY**.
6. Click **COMPANIES**.
7. Click the squeezed company.
8. Add up the six figures under **WHY THE PRICE MOVED**, from **Earnings** to **Flow**. A dash counts as 0.
9. Check the sum is the figure beside **Total**.
10. Check **This event** is not a dash.
11. Rest the pointer on **This event**.
12. Check the tooltip says a short squeeze is counted here.
13. Click **Ready for New Year**.
14. Click **COMPANY**.
15. Add up the six figures again.
16. Check the sum is the figure beside **Total**.

<a id="section-cq"></a>

### CQ - The glossary in the escape menu (decisions.md D415)

One machine, no Steam. To check a checkout before exporting: the file
`src/ui/glossary_list.gd` exists.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Click **START**.
4. Press **Escape**.
5. Check there is a **GLOSSARY** button under **YEAR BY YEAR**.
6. Click **GLOSSARY**.
7. Check the page starts with **SHARES AND COMPANIES** and the term **Stock**.
8. Check the line under Stock's definition says a stock is called a stalk.
9. Scroll down with the mouse wheel over the list.
10. Check the list moves and the **BACK** button stays put.
11. Scroll to the end.
12. Check the last line names Investor.gov.
13. Click **BACK**.
14. Check the menu's buttons are back.
15. Click **GLOSSARY**.
16. Check the page is at its top again.
17. Press **Escape**.
18. Check the menu's buttons are back, and the menu is still open.
19. Press **Escape**.
20. Check the menu is gone and the match is as it was.

<a id="section-cr"></a>

### CR - The help cursor on glossary terms (decisions.md D416, D423)

One machine, no Steam, a real mouse. To check a checkout before exporting: the
file `src/ui/glossary_links.gd` exists and `src/ui/game_cursors.gd` does not.

1. Start the game.
2. Check the pointer is Windows' own.
3. Click **SINGLE PLAYER**.
4. Set **Game** to **StalkleHeads**.
5. Click **START**.
6. Move the pointer onto the **NAME** heading of the table.
7. Check the pointer is the plain pointer, not the pointing hand.
8. Check the heading lights up.
9. Move the pointer onto the **P/E** heading.
10. Check the pointer is the pointer with a question mark.
11. Click the heading.
12. Check the table sorts as it did before.
13. Right-click the **DIV** heading.
14. Check the glossary opens with **Dividend** as its first line.
15. Press **Escape**.
16. Press **Escape**.
17. Move the pointer onto a company's name in the table.
18. Check the pointer is the pointing hand.
19. Click **MARKET**.
20. Rest the pointer on **Mood**.
21. Check the pointer is the pointer with a question mark.
22. Right-click.
23. Check the glossary opens at a term.
24. Press **Escape**.
25. Press **Escape**.
26. Click **EXCHANGE**.
27. Right-click a company's name.
28. Check nothing opens.

<a id="section-cs"></a>

### CS - Clickable rows light under the mouse (decisions.md D424-D427)

One machine, no Steam, a real mouse. To check a checkout before exporting: the
file `tests/unit/test_row_hover.gd` exists.

1. Start the game.
2. Click **SINGLE PLAYER**.
3. Set **Game** to **StalkleHeads**.
4. Click **START**.
5. Move the pointer onto a company's name in the table.
6. Check the whole row lights up, in a gray-green band.
7. Check the pointer is the plain pointer, not the pointing hand.
8. Move the pointer along the same row onto its price.
9. Check the row is no longer lit.
10. Move the pointer onto the row's **BUY** button.
11. Check the row is not lit.
12. Move the pointer back onto the company's symbol.
13. Check the row lights up.
14. Click.
15. Check the company's page opens.
16. Click **EXCHANGE**.
17. Move the pointer onto an industry line such as **ENERGY**.
18. Check the whole line lights up.
19. Check the pointer is the plain pointer.
20. Move the pointer down the table without stopping.
21. Check only the row under the pointer is lit, and no row stays lit behind it.
22. Click **INDUSTRIES**.
23. Move the pointer onto an industry's row.
24. Check the row lights up.
25. Click the row.
26. Check that row is now shown as selected.
27. Move the pointer off it and back on.
28. Check the selected row looks the same with the pointer on it.
29. Move the pointer onto a different row, a striped one.
30. Check it lights up.
31. Move the pointer off it.
32. Check it is striped again.
33. Click **EXCHANGE**.
34. Buy one share of any company.
35. Move the pointer onto that company's symbol under **YOUR STALKS** at the right.
36. Check the whole line lights up, with the plain pointer.
37. Move the pointer onto the line's **SELL** button.
38. Check the line is not lit.
39. Click the symbol under **YOUR STALKS**.
40. Check the company's page opens.
41. Click **MUSIC**.
42. Move the pointer onto the equalizer's bands.
43. Check the pointer is the plain pointer.
44. Drag a band up.
45. Check the band moves.
46. Click **EXCHANGE**.
47. Click **Ready for New Year**.
48. Move the pointer onto the wide box at the top that holds the year's event.
49. Check the whole box lights up in the same band, with the plain pointer.
50. Move the pointer slowly from the text to the box's edge.
51. Check the box stays lit the whole way.
52. Move the pointer off the box.
53. Check the box is dark again.
54. Click the box.
55. Check the year in review opens.
56. Close it.
57. Click **MUSIC**.
58. Move the pointer onto a track in the list.
59. Check the track's line lights up.
60. Move the pointer onto the next track.
61. Check only that line is lit.
62. Double-click it.
63. Check the track plays.

<a id="section-ct"></a>

### CT - The playing track's mark (decisions.md D430)

Needs the soundtrack, so use an exported build or the main folder.

1. Start a StalkleHeads match.
2. Click the **MUSIC** tab.
3. Double-click any track in the list.
4. Check a small green triangle shows at the left of that track's line,
   pointing right.
5. Check the triangle is the one drawn in
   `assets/sprites/ui/music-player/play_track-list.png` (D432).
6. Check every pixel of it is the same green, with none dimmer than the rest.
7. Check it stands about level with the middle of the track's name.
8. Click **PAUSE** under the list.
9. Check the triangle is replaced by two upright bars.
10. Click **PLAY** under the list.
11. Check the triangle is back.
12. Check the triangle on the **PLAY** button is unchanged: larger than the
    one in the list.

<a id="section-cu"></a>

### CU - The music player's symbols are sprites (decisions.md D431)

1. Start a StalkleHeads match.
2. Click the **MUSIC** tab.
3. Check the five buttons under the list show back, play, pause, stop and
   next, each as drawn in `assets/sprites/ui/music-player/`.
4. Check the stop button's square is the one drawn in `stop.png`.
5. Move the mouse onto the **back** button.
6. Check the button turns bright and its symbol dark.
7. Double-click any track.
8. Check the **play** button is lit green with a green symbol.
9. Check the **MUSIC** tab button shows a small play triangle after its name.
10. Click **PAUSE**.
11. Check the track's line shows two upright bars at its left, all one green.
12. Check the **MUSIC** tab button shows two bars.
13. Click **STOP**.
14. Check the **MUSIC** tab button shows a small square.
15. Check the mute button shows a gray speaker with a red cross.
16. Click the mute button.
17. Check it shows a light speaker with sound lines and no cross.
18. Click the **shuffle** button.
19. Check its crossed arrows turn green.
20. Look at the arrows each side of **8 bit** and **8 kHz**.
21. Check each left arrow points left, each right arrow points right, and
    the two are the same triangle.

<a id="section-cv"></a>

### CV - The company in the year's news is a link (decisions.md D444) — **passed 2026-12-19**, on the first run

1. Start a single-player StalkleHeads match.
2. Click **Ready for New Year** until the news says what it did to one company,
   such as "Seed Genes fell by 5".
3. If the news did not open by itself, click the news bar at the top.
4. Check the company's name in that line is underlined and the line is still red
   or green.
5. Click in the panel beside that line, not on the name.
6. Check the news closes and nothing else opens.
7. Click the news bar at the top.
8. Move the mouse onto the underlined name.
9. Check the mouse shows a hand.
10. Click the name.
11. Check the news closes and that company's page opens.
12. Click the **MARKET** tab.
13. Scroll the right half down to **THIS YEAR'S NEWS**.
14. Click the underlined name in the line that says what the news did.
15. Check that company's page opens.

<a id="section-cw"></a>

### CW - Saving and loading a single-player game (decisions.md D452) — **passed 2026-12-22**

1. Start a single-player Stalks Stalks Stalks match with Loans on.
2. Click **Ready for New Year** three times.
3. Buy some of any stalk.
4. Press **Escape**.
5. Check **SAVE GAME** is above **LEAVE TO TITLE SCREEN**.
6. Click **SAVE GAME**.
7. Check the name box says "Stalks Stalks Stalks, year 3 of 10".
8. Click **SAVE**.
9. Check the line under the name says it was saved, in yellow.
10. Write down your cash and the stalks you hold.
11. Click **BACK**, then **BACK TO THE GAME**.
12. Click **Ready for New Year**.
13. Press **Escape** and click **SAVE GAME**.
14. Change the name to the one saved in step 8, "Stalks Stalks Stalks, year 3 of 10".
15. Click **SAVE**.
16. Check a box asks whether to replace that save.
17. Click **Cancel**.
18. Click **LEAVE TO TITLE SCREEN**, then **Leave**.
19. On **SINGLE PLAYER**, check **LOAD GAME** is left of **START**.
20. Click **HOST ONLINE** and check **LOAD GAME** is not there.
21. Click **SINGLE PLAYER**, then **LOAD GAME**.
22. Check the save is listed with "Year 3 of 10", "Single player" and "Loans".
23. Click **LOAD** on it.
24. Check the year is 3, and the cash and stalks are the ones written down in step 10.
25. Click **Ready for New Year** until the game ends.
26. Press **Escape**, click **SAVE GAME**, then **SAVE**.
27. Click **LEAVE TO TITLE SCREEN**, then **Leave**.
28. Click **LOAD GAME**, then **LOAD** on the newest save.
29. Check the result screen opens.
30. Click **JUST ONE MORE TURN**.
31. Check the board opens and the year label has no "/10", such as "Year: 11".
32. Press **Escape**, click **SAVE GAME**, then **SAVE**.
33. Leave to the title screen and load that save.
34. Check the year label still has no "/10".
35. Leave to the title screen and click **LOAD GAME**.
36. Click the **X** on one save.
37. Check a box asks whether to delete it.
38. Click **Delete**.
39. Check the save is gone from the list.
40. Click **BACK** and check the game settings are back.
41. Start a single-player StalkleHeads match with Margin on.
42. Click **Ready for New Year** twice.
43. Save it from the escape menu.
44. Leave to the title screen and load it.
45. Check the year, your cash and the whispers on the **MARKET** tab are as they were.
46. Close the game window.
47. Start the game again.
48. Click **LOAD GAME** and check every save is still listed.

<a id="section-cx"></a>

### CX - Saving and loading a hosted game (decisions.md D453) — **passed 2026-12-22**, in both modes

Two computers, A and B, each signed in to its own Steam account, each running
the same local export.

1. On A, click **HOST ONLINE**.
2. Leave **Invite only** off, type "Save test" in **Game name** and click **HOST ONLINE**.
3. On B, click **JOIN GAME**.
4. Click **JOIN** on "Save test".
5. On B, click **READY**.
6. On A, click **START**.
7. On both, click **Ready for New Year** twice.
8. On B, buy some of any stalk.
9. On B, write down B's cash and the stalks B holds.
10. On A, press **Escape**.
11. Check **SAVE GAME** is there.
12. Click **SAVE GAME**, then **SAVE**.
13. Check the line under the name says it was saved.
14. On B, press **Escape**.
15. Check there is no **SAVE GAME**.
16. On B, click **LEAVE TO TITLE SCREEN**, then **Leave**.
17. On A, click **BACK**, then **LEAVE TO TITLE SCREEN**, then **Leave**.
18. On A, click **SINGLE PLAYER**, then **LOAD GAME**.
19. Check "Save test" is not listed.
20. Click **BACK**.
21. Click **HOST ONLINE**, then **LOAD GAME**.
22. Check "Save test" is listed with "Year 2 of 10" and "2 players".
23. Click **LOAD** on it.
24. Check the lobby opens, named "SAVE TEST".
25. Check B's row is faint and says **SEAT HELD** and **AWAY**, with **FREE SEAT** beside it.
26. Check **MAKE PUBLIC** is left of **INVITE**.
27. On B, click **JOIN GAME**.
28. Check "Save test" is not in the list.
29. On A, click **MAKE PUBLIC**.
30. Check **MAKE PUBLIC** is gone.
31. On B, click **REFRESH** until "Save test" is in the list.
32. On B, click **JOIN** on it.
33. Check B's row on both computers shows B's name, no longer faint, and **WAITING**.
34. On B, click **READY**.
35. On A, click **START**.
36. Check both computers show the board at year 2.
37. On B, check the cash and stalks match what was written down in step 9.
38. On B, press **Escape**, click **LEAVE TO TITLE SCREEN**, then **Leave**.
39. On A, press **Escape**, click **LEAVE TO TITLE SCREEN**, then **Leave**.
40. On A, click **HOST ONLINE**, then **LOAD GAME**, then **LOAD** on "Save test".
41. Click **FREE SEAT** on B's row.
42. Check the row now says **SEAT FREE** and **FREE SEAT** is gone.
43. Click **MAKE PUBLIC**.
44. On B, click **JOIN GAME**, then **REFRESH** until "Save test" is listed.
45. Click **JOIN** on "Save test".
46. Check B is in the freed seat on both computers: B's Steam name, no longer faint, no **SEAT FREE**.
47. On A, click **START**.
48. On B, check the cash and stalks are still the ones written down in step 9.
49. On A, press **Escape**, click **LEAVE TO TITLE SCREEN**, then **Leave**.
50. On A, click **HOST ONLINE**, then **LOAD GAME**, then **LOAD** on "Save test".
51. Click **START** without B joining.
52. Check the board opens and B's name in **Player Rankings** ends "(away)" with a grey dot.

Not covered here: a freed seat going to a different Steam account, which
needs a third computer; online names are Steam names, so in steps 41-46 the
seat is taken by the same account under the same name. And B coming back into
a loaded game after its start. Its lobby
is hidden once started, and B's REJOIN GAME points at the old lobby, so only a
Steam invite reaches it. The rule is covered by the suite.

<a id="section-cy"></a>

### CY - A client saves a hosted game (decisions.md D454) — **passed 2026-12-22**

Two computers, A and B, as in CX. Run it once in Stalks Stalks Stalks and once
in StalkleHeads.

1. On A, click **HOST ONLINE**.
2. Leave **Invite only** off, type "Client save" in **Game name** and click **HOST ONLINE**.
3. On B, click **JOIN GAME**.
4. Click **JOIN** on "Client save", then **READY**.
5. On A, click **START**.
6. On both, click **Ready for New Year** three times.
7. On B, buy some of any stalk.
8. On B, write down B's cash, the stalks B holds, and A's net worth in **Player Rankings**.
9. In StalkleHeads, on B, also write down the first two whispers on the **MARKET** tab.
10. On B, press **Escape**.
11. Check **SAVE GAME** is there.
12. Click **SAVE GAME**, then **SAVE**.
13. Check the line under the name says it was saved.
14. On B, click **BACK**, then **LEAVE TO TITLE SCREEN**, then **Leave**.
15. On A, press **Escape**, click **LEAVE TO TITLE SCREEN**, then **Leave**.
16. On B, click **HOST ONLINE**, then **LOAD GAME**.
17. Check "Client save" is listed with "Year 3 of 10".
18. Click **LOAD** on it.
19. Check A's row is faint and says **SEAT HELD** and **AWAY**.
20. Check B's row says **HOST** and **YOU**.
21. On B, click **MAKE PUBLIC**.
22. On A, click **JOIN GAME**, then **REFRESH** until "Client save" is listed.
23. Click **JOIN** on it.
24. Check A's row on both computers shows A's name, no longer faint.
25. On A, click **READY**.
26. On B, click **START**.
27. Check both computers show the board at year 3.
28. On B, check B's cash and stalks and A's net worth match step 8.
29. In StalkleHeads, on B, check the first two whispers on the **MARKET** tab match step 9.
30. On both, click **Ready for New Year**.
31. Check the year moves to 4 on both computers.

### Known gaps, so they are not surprises

- **The release build was played from Steam on 2026-12-20** (version 1.0.0,
  after D445 to D450), uploaded to the `testing` branch and installed on two
  machines with two accounts. All passed: a client leaving and rejoining,
  including after a year had been played without it; host migration, and the
  old host rejoining; going back to the lobby after a game; a client leaving
  and the host carrying on; playing on after the end; the installed folder
  holding `THIRD_PARTY_LICENSES.txt` and no `steam_appid.txt`; v1.0.0 on the
  title screen; the overlay; the lobby list, with a started game leaving it; an
  invite accepted with the game running and with it closed; a base game online;
  a finished game not offered to rejoin; and a solo game. **Still not run from
  an installed build:** a host leaving a match of three or more (test R).

- **Everything below was found with locally exported builds until
  2026-11-20**, when the game first went up as a Steam **beta branch** and was
  played from two real installs. Steam invites, host migration and rejoining
  all worked that way. That is a stronger result than it sounds: an installed
  build exercises the App ID, the depot and Steam's own overlay and invite
  plumbing, none of which a local export touches. Where an entry below says
  "confirmed in play" without saying how, it means a local export - the
  beta-branch run is the only one so far that covers the real pipeline.
- **The rematch has been played**, on 2026-11-20, the day it was built: a
  client asking for one and the host seeing the request, both players going
  back to the lobby and playing again, a different market the second time, the
  host starting a rematch alone, and a rematch surviving a host migration. The
  notice on the final board - the host's view of a request, and a client being
  told the host has reopened the lobby - was confirmed the same day. What that
  run did *not* cover is a player who declines, or a rematch from an installed
  build rather than the editor.

- **Steam's friends list was run on the beta build** (B6j). **Join Game** is
  offered for an ordinary online game and works; it is **not** offered for an
  invite-only one, which is what `k_ELobbyTypePrivate` means and is therefore
  the right answer rather than a gap. See B6j.

- **The two panels that would not hold still were confirmed in play on
  2026-11-20** (D125): the result card no longer changes size when you switch
  between FINAL STANDINGS and YEAR BY YEAR, the lobby card no longer grows when
  somebody joins, and the lobby now sits where the title screen does. The title
  screen's own message (D126) has **not** been looked at in play - A8f 7a-7e.

- **Achievements are not being tested, on purpose.** They are implemented and
  their thresholds are covered by 28 tests, but the App ID is the published
  game's, so unlocking one here awards it for real on the tester's Steam
  account. `resetAllStats(true)` is the only undo and it wipes everything.
  See decisions.md D70.
- **Host migration works, confirmed in play on 2026-11-18** with two accounts
  on two machines, after failing three times (D106, D107, D108). The logs are
  the evidence, and they are the reason to keep logging it (D108a): three
  handovers, in both directions, one of a lobby and two of a match in
  progress. Each surviving player took over and carried on - "now hosting the
  moved match as p1" - which is what distinguishes a migration from a game
  quietly continuing single-handed, and is not distinguishable on screen.
- **One path has still never run: reconnecting to somebody else.** With two
  accounts the survivor is always the one Steam promotes, so every real
  handover so far has taken the BECOME_HOST branch. The JOIN_NEW_HOST branch -
  Steam names a third player and this one reconnects to them - exists only in
  `test_main_migration.gd`. Steps 37-40 need the third machine.
- **A rejoining player's year-by-year page was empty before their rejoin**,
  found in play on 2026-11-19, fixed and **confirmed in play the same day**
  (D118). The whole record now travels with the welcome. The run covered all
  three ways of arriving mid-match: a client that left and rejoined, a client
  reconnecting after a host migration, and a match where the host migrated
  back and forth. Host and client agreed on the year-by-year page in every
  case.

  Note what that run did **not** establish: with two accounts the survivor is
  always the player Steam promotes, so a handover "back and forth" is still
  BECOME_HOST each time. The JOIN_NEW_HOST branch remains untried in play.
- **Reclaiming a seat works, confirmed in play on 2026-11-19** by running B6
  end to end. That run also answered the one question the code could not:
  **Steam does admit a client into a lobby that is joinable but unlisted.**
  The whole feature rested on it, and reading the code could only show that
  nothing in *this* project closes the door (D111). It is now observed rather
  than inferred.
- **A kick takes a few seconds to land over Steam**, where it is immediate over
  a direct connection. Steam's lobby callbacks are not instant and the game
  waits for them rather than guessing; it is slow, not broken. Observed in the
  first two-account game and left alone.

---

## Reporting back

For anything that fails, the useful things are: which step, what you expected,
what happened instead, and a screenshot if it is visual. Layout faults have
been diagnosed far faster from a screenshot than from a description.

If a build misbehaves, run `StalksStalksStalks.console.exe` instead of the
plain one — it prints errors to a terminal window.
