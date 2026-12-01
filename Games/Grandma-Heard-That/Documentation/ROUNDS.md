# Rounds 1–100 and Endless Mode

**Status legend:** ✅ implemented and playable · 📝 designed only (not implemented)

Only rounds **1–5 are implemented**. Rounds 6–100 below are *design concepts*. Until a
round is built, the game serves a clearly labelled **Remix** in its place (one of the
five authored rounds, cycled, at that round number's difficulty), and rounds **101+** are
**Endless** remixes with difficulty continuing to climb toward its caps. Nothing in the
game claims a remix is the designed round.

Difficulty for every round comes from `DifficultyModel` (`data/tuning.json`): Grandma's
hearing ×0.8 → ×2.0, walk 1.45 → 2.2 m/s, chase 2.55 → 3.7 m/s, vision 7 → 13 m, search
8 → 18 s, sleep-decay 5 → 2 /s across rounds 1–100 (ease-in curve), then slow endless
growth with hard caps.

## How a round is made
A round is an entry in `Game/data/rounds.json` (see the five existing ones): title, intro,
tip, `props` configuration, `doors` states, sleep `gags`, ordered `steps`
(`{text, event, target, marker}`) and optional `rewind_on`. Concepts marked **[data]**
below can be built from existing props/events; **[new prop]** / **[new system]** need code
first.

## Act I — Midnight Snacks (1–10)

| # | Title | Concept | Needs |
|---|---|---|---|
| 1 | The Cookie Heist ✅ | Steal one cookie (lid clinks), back to the fort. | — |
| 2 | Fridge Raid ✅ | Noisy fridge seal, grab chocolate milk, close before the door alarm. | — |
| 3 | The Floor Is Lava (Loud Lava) ✅ | Cross the creaky hallway for your toy robot. | — |
| 4 | Confiscated ✅ | Phone on Grandma's nightstand lights up; grab it before it rings. | — |
| 5 | The Burrito Protocol ✅ | Microwave a burrito; stop it in the green window before the BEEP. | — |
| 6 | Pudding Cup 📝 | Peel a crinkly foil lid — hold-to-peel slowly or it crackles. | [new prop] |
| 7 | Fizzy Business 📝 | Open a shaken soda can without the PSSHHT (let it settle first). | [new prop] |
| 8 | Popcorn Panic 📝 | Microwave popcorn: popping accelerates; stop between pops. | [data + microwave variant] |
| 9 | Deep Freeze 📝 | Ice cream from the basement chest freezer — via the creaky stairs. | [new prop] |
| 10 | Sleepwalker 📝 | Act finale: Grandma sleep-walks a patrol route through the kitchen while you finish a 3-snack list. | [new system: patrol] |

## Act II — The Hearing Aid (11–20)

| # | Title | Concept |
|---|---|---|
| 11 | Hearing Aid Heist 📝 | Her hearing aid is on the nightstand; take it and her hearing drops by half for the round. |
| 12 | Feedback Loop 📝 | The hearing aid whistles when you get near metal; route around the radiator. |
| 13 | Battery Swap 📝 | Swap its dead battery so she *doesn't* notice in the morning — return it exactly. |
| 14 | Volume Knob 📝 | Someone turned her TV to 100. Turn it down before the ad break blasts. |
| 15 | The Remote 📝 | Find the TV remote in 4 possible places (randomised). |
| 16 | Hide-and-Squeak 📝 | Squeaky dog toy everywhere on the floor; one step = a squeak. |
| 17 | Rocking Chair 📝 | Her knitting fell under the rocking chair; it rocks (and creaks) if you bump it. |
| 18 | Night Light Out 📝 | Hallway night light is off: flashlight only (she sees light). |
| 19 | Static 📝 | Old radio turns on randomly; find and unplug it. |
| 20 | She Can Hear Again 📝 | Act finale: new hearing aid arrives — Grandma hearing ×1.5, retrieve the box from the porch. |

## Act III — Feathered Problems (21–30)

| # | Title | Concept |
|---|---|---|
| 21 | The Chicken 📝 | A chicken got into the basement. Herd it back out (it clucks when startled). |
| 22 | Egg Hunt 📝 | Collect 6 eggs; drop one and it cracks loudly. |
| 23 | Rooster Hour 📝 | A rooster crows on a timer — finish before 5:00 AM. |
| 24 | Feather Duster 📝 | Feathers make you sneeze if you run (mic-free sneeze event). |
| 25 | Coop Escape 📝 | Three chickens loose in three rooms. |
| 26 | Chicken Choir 📝 | Chickens cluck when you're loud *in real life* — the mic now has two listeners. |
| 27 | The Golden Egg 📝 | A shiny egg under Grandma's pillow. Under. Her. Pillow. |
| 28 | Omelette 📝 | Cook eggs: sizzling pan masks noise but the smoke alarm doesn't. |
| 29 | Fox in the House 📝 | A fox scares the chickens periodically — use the chaos as cover. |
| 30 | Mother Hen 📝 | Act finale: a protective hen follows you and squawks when you stop. |

## Act IV — The Goat (31–40)

| # | Title | Concept |
|---|---|---|
| 31 | Goat? 📝 | There's a goat in the living room. Nobody knows why. Lead it out with cabbage. |
| 32 | It Eats Everything 📝 | The goat eats objective items unless you get there first. |
| 33 | Baaa 📝 | The goat bleats when it can't see you — keep line of sight. |
| 34 | Headbutt 📝 | The goat charges at doors; slammed doors wake Grandma. |
| 35 | Goat on the Stairs 📝 | Get the goat down the creaky stairs. |
| 36 | Goat Yoga 📝 | Grandma's yoga mats everywhere; the goat likes them. |
| 37 | Garden Raid 📝 | The goat ate the lettuce; replace it before breakfast. |
| 38 | Two Goats 📝 | There are two now. |
| 39 | Goat Whisperer 📝 | Hum (mic!) quietly to calm the goat — but not too loud. |
| 40 | G.O.A.T. 📝 | Act finale: goat + chickens + Grandma. |

## Act V — Alarm Clocks (41–50)

| # | Title | Concept |
|---|---|---|
| 41 | Tick Tock 📝 | Disarm one alarm clock set for 3:00 AM before it rings. |
| 42 | Snooze 📝 | Three clocks, staggered timers. |
| 43 | Hidden Clock 📝 | It's ticking… somewhere. Follow the sound. |
| 44 | The Cuckoo 📝 | The cuckoo clock pops out on the hour. |
| 45 | Grandfather Clock 📝 | Stop the pendulum without the chime. |
| 46 | Kitchen Timers 📝 | Egg timers in every drawer. |
| 47 | Wind-Up 📝 | Windup toys march across the floor; catch them. |
| 48 | Daylight Saving 📝 | Set every clock back one hour, quietly. |
| 49 | Ring Ring 📝 | Landline phone: unplug it before the call connects. |
| 50 | Midnight Chorus 📝 | Act finale: 12 clocks, 12 rooms, one minute. |

## Act VI — Grandpa (51–60)

| # | Title | Concept |
|---|---|---|
| 51 | Grandpa Is Home 📝 | Grandpa sleeps in the armchair, wakes at sounds, *also* tells Grandma. |
| 52 | Snore Cover 📝 | Grandpa's snores mask your noise — move only on the snore. |
| 53 | Grandpa's Teeth 📝 | Return his dentures from the bathroom to the glass. |
| 54 | Midnight Bathroom Trip 📝 | Grandpa walks to the bathroom every few minutes. |
| 55 | Pipe Collection 📝 | Return his pipe to the rack (rattles). |
| 56 | Model Trains 📝 | His train set is on a timer; it toots. |
| 57 | War Stories 📝 | He sleep-talks loud war stories — use them as cover. |
| 58 | Two Light Sleepers 📝 | Both grandparents, separate rooms. |
| 59 | The Recliner 📝 | His recliner snaps upright if you lean on it. |
| 60 | Grandparents' Anniversary 📝 | Act finale: both awake, slow-dancing in the kitchen. Get the cake. |

## Act VII — The Knitting Club (61–70)

| # | Title | Concept |
|---|---|---|
| 61 | Sleepover 📝 | Four grannies asleep in the living room. |
| 62 | Yarn Trap 📝 | Yarn strung across halls trips you (loud fall). |
| 63 | Needle in a Haystack 📝 | Find Grandma's lucky knitting needle in the yarn basket. |
| 64 | Gossip 📝 | Two grannies whisper-gossip awake; you must pass in their blind spot. |
| 65 | Tea Time 📝 | Kettle whistles; take it off the stove in time. |
| 66 | Scarf Relay 📝 | Deliver the finished scarf to each granny's bag. |
| 67 | Bingo Night 📝 | Bingo balls roll across the floor. |
| 68 | Book Club Crossover 📝 | A rival book club joins. |
| 69 | Knit-Off 📝 | Swap the competition scarves. |
| 70 | Club President 📝 | Act finale: the president has *perfect* hearing. |

## Act VIII — Thunderstorm (71–80)

| # | Title | Concept |
|---|---|---|
| 71 | Thunder Cover 📝 | Thunder masks all noise for 2 s after each lightning flash — time your moves. |
| 72 | Power Out 📝 | Flashlight only, power returns randomly (TV blares). |
| 73 | Leaky Roof 📝 | Place buckets under drips before they splash. |
| 74 | Open Window 📝 | Close banging shutters. |
| 75 | Generator 📝 | Start the basement generator (LOUD) at the right thunder clap. |
| 76 | Candlelight 📝 | Candles reveal you to Grandma; blow them out. |
| 77 | Flooded Basement 📝 | Splashing water is noisy. |
| 78 | Lightning Shadows 📝 | Flashes reveal you — hide before the flash. |
| 79 | Storm Siren 📝 | Siren test at 4 AM: shut down the weather radio. |
| 80 | Eye of the Storm 📝 | Act finale: total silence in the eye — mic sensitivity doubled. |

## Act IX — Surprise Party (81–90)

| # | Title | Concept |
|---|---|---|
| 81 | Balloon Animals 📝 | Inflate balloons quietly (pop risk). |
| 82 | Streamers 📝 | Hang decorations (ladder creaks). |
| 83 | Bake a Cake 📝 | Mixer noise vs. whisk by hand (slow). |
| 84 | Candles 📝 | Hide 80 candles. |
| 85 | Party Poppers 📝 | Sneak the poppers past a sensitive Grandma. |
| 86 | The Banner 📝 | Spell HAPPY BIRTHDAY in the right order. |
| 87 | Guest List 📝 | Let relatives in the back door one by one. |
| 88 | The Present 📝 | Wrap the gift (tape screech). |
| 89 | Rehearsal 📝 | Everyone hides; one cough (mic) ruins it. |
| 90 | SURPRISE! 📝 | Act finale: keep her asleep until sunrise. |

## Act X — The Long Night (91–100)

| # | Title | Concept |
|---|---|---|
| 91 | Greatest Hits I 📝 | Cookie + fridge + burrito in one round. |
| 92 | Greatest Hits II 📝 | Phone + creaky floor + chickens. |
| 93 | Everyone's Awake 📝 | Grandpa, goat and club — pick your route. |
| 94 | No Hiding 📝 | All hiding spots are locked. |
| 95 | Whisper Only 📝 | Mic threshold halved. |
| 96 | Lights Out 📝 | No lights except your phone. |
| 97 | Speedrun 📝 | 60-second timer. |
| 98 | Sleepless 📝 | Grandma never fully sleeps — she starts suspicious. |
| 99 | The Last Cookie 📝 | One cookie left, in the jar, in her bedroom. |
| 100 | **GRANDMA HEARD THAT! (final boss)** 📝 | Grandma with experimental super hearing aids and turbo slippers: a multi-phase chase through the whole house and out the front door at dawn. |

## Endless mode (101+)
Implemented as remixes today. Planned: procedurally combined objectives from the
round pool, random prop placement, random gags, and modifiers (No Hiding, Whisper
Only, Lights Out) layered as the count rises; personal best = highest endless round.
