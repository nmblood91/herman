## Calibration
Settings you set once. Most never need changing.

### System Time
The lights follow the planter's own clock. If the time shown isn't your local
time, press **Sync to Local Time**.

Times show as 2:00 PM. Switch the clock toggle to **24-hour** to show 14:00
instead, everywhere in the app. The time boxes you type into, such as quiet hours,
follow your phone or computer's own setting.

### Network name
The address you type to open the planter, such as herman.local. Only change it
if you have more than one planter at home. After renaming, use the new address.

### Limit / home switch
Tests the switch the arm touches when it homes. Press **Watch for 20s**, then
press the switch with your finger. The reading should change while you hold it.

### Motor direction
Checks the motor turns the right way before the arm homes for the first time.
If it turned the wrong way, homing would drive the arm into the far end of the
rail. Until this test passes, the arm won't home or move.
1. Slide the arm by hand to the middle of the rail. If it won't slide, press
   **Release motors**.
2. Press **Turn motor**. The arm moves 10 mm.
3. Say which way it went. **Toward the switch** passes the test. **Away from
   the switch** reverses the motor's direction, then asks you to test again.

Test again after rewiring the motor or replacing it.

### Pump
Measures how much water the pump moves, so each watering is the right amount.
1. Put the nozzle over a cup on a kitchen scale.
2. Press **Run calibration**. The pump runs for 60 seconds.
3. Run it once to fill the tube, and throw that water away.
4. Run it again, and enter the grams of water in the cup. One gram is one
   milliliter.
5. Press **Save flow rate**.

### Moisture probes
Records each probe's reading in open air, which is its "completely dry" point.
Take all four probes out of the soil, wipe them clean and dry, and press
**Calibrate dry (air)**. A probe that reads very differently from the others may
be faulty.

To check a probe is working, press **Show live readings**. Every probe's
number updates every 2 seconds. Hold a probe in your hand or dip it in water,
and its number should rise. A probe whose number doesn't move, or that says
"not answering", needs its plug and cable checked.

### LED strip
Choose your strip type first. Then use the **Red**, **Green** and **Blue**
buttons. If the color on the strip doesn't match the button, change the color
order until it does.

### System Values
**Restore to Defaults** puts every setting back to how the planter came. Your
plant profiles, soil profiles and history are kept.

### Software and Recent Logs
Version details and a record of what the planter has done recently. You'll only
need these if support asks for them.

**Updates.** The planter looks for a new version once a day. When one is ready,
a note appears at the top of this tab and a dot on the tab's name. Nothing
installs by itself. To install it, hold **Hold to update** under Software. The
planter pauses watering for a minute or two while it installs and restarts,
and the page reloads on its own. **Check for updates** looks right away instead
of waiting for the daily check. If you'd rather wait, **Not now** hides the
note until the next version comes out.

### If something looks wrong
| What you see | What to do |
|---|---|
| The home switch reading never changes | The switch or its cable may be loose. Contact support. |
| "The clock has not reached a time server yet" | The planter isn't online yet. Check its Wi-Fi. |
| A pot shows "no usable scale" | That pot's soil profile has no field capacity. See [Soil Profile Editor](#soil-profile-editor). |
