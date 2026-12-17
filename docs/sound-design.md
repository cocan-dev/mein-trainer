# Sound design

Written 2026-12-17, before any more sound is built. The first try used noise and tones made by ffmpeg. It sounded
like beeps and swooshes, and the wind was bad. Synthesized noise cannot make wind, birds or a crowd. This plan
starts from how the ride should *sound* and works back to the tools.

## 1. What the rider should feel

Col du Sofa is a sunny, funny, alpine ride you do in your living room. The sound has one job: make the room
disappear. It is not an effect on top of the picture.

- **Outdoors first.** Most of the time you hear a place (a meadow, a village, a crowd), not an effect.
- **Less is more.** Silence between sounds is part of the design. A sound that plays all the time stops being heard,
  and then it only tires the ears. Wind in particular must be *small*: a rider on a trainer hears a trainer, not a
  storm.
- **Everything has a reason.** Each sound answers something in the ride: speed, slope, weather, a rider going by, the
  finish, the coach.
- **The goat is the star.** His voice is the one thing people remember. Everything else makes room for him.

## 2. Standards to design against

These come from game and mobile audio practice (Audiokinetic, game audio mixing guides). Where sources differ, the
range is given, and the final numbers are set by ear on real devices.

| Topic | Standard for this app |
|---|---|
| Overall loudness | About -16 to -18 LUFS integrated for a typical ride (mobile range), measured with ffmpeg `loudnorm` |
| Peaks | True peak at or under -1 dBTP on the master, with a limiter on the output |
| Balance | Voice about 4 LU above the ambience. Events (cheers, bells) about 2 LU above it. Ambience is the quietest layer |
| Ducking | While the goat speaks, ambience and events drop about 6 dB, fast in (about 100 ms), slow out (about 600 ms) |
| Loops | Ambience loops at least 30 seconds, seamless, with no one sound that stands out and would be noticed coming round |
| Variation | A one-shot sound has 3 to 8 versions, played in random order, never the same one twice in a row, with a little random pitch (up to about 2 semitones) and pan |
| Detail | Anything that stands out (a bird, a bell, a shout) is its own one-shot, placed at random times. It is never baked into a loop |
| Format | 48 kHz. Stereo for places, mono for sounds with a point of origin. Ogg Vorbis, quality 5. About 8 MB for everything |
| Other audio | Music or a podcast on the phone keeps playing: the app sound mixes with it and never takes focus |
| Safety | Never a sudden loud sound. A rider can switch every layer off, and the app respects that |
| Check on | Phone speaker, earbuds, and the TV speakers. A mix that works only on one of them is not done |

## 3. The layers

Four buses, each with its own volume, all into one master with a limiter.

```
Places  (ambience, weather)   ┐
Bike    (tyres, freewheel)    ├─> master + limiter ─> speaker
Events  (cheers, bells, birds)┤
Goat    (voice, bleats)       ┘   the goat ducks the other three
```

### 3.1 Places: the world around the rider

A base bed, picked by the weather, with the sky and time of day deciding which one.

| Situation | What is heard |
|---|---|
| Clear or partly cloudy, day | Open meadow: soft breeze in grass, far-off birds, insects |
| Overcast | The same, calmer and darker, with fewer birds |
| Fog | Muffled and close. Almost no birds |
| Night | Crickets and a soft breeze |
| Drizzle, rain | Rain on grass and leaves. Light or heavy by strength. No birds |
| Snow | Muffled quiet, very faint air |
| Thunder | The rain, plus a far thunder now and then (3 versions) |

Birds, far cowbells and insects are placed as one-shots at random times, 8 to 20 seconds apart, so the bed never
sounds like a loop.

### 3.2 Bike: the sound of the machine

This is the first thing the rider should hear, before any place and far before any wind. If the avatar pedals, you
hear the pedals. If the avatar rolls, you hear the road. A rider on a bike hears the machine close up (tyres, chain,
cranks) and only at real speed the air. (Added after the first listening test, when the bike was missing.)

- **Tyres on tarmac**: a steady hum with a fine crackle of tiny stones. It is there whenever the bike moves, grows in
  level and pitch with speed, and is the base of the whole bike layer.
- **Pedal strokes**: a soft mechanical *thunk* of the cranks, one for each leg. They are one-shots, **played at the
  moment the avatar's crank passes the bottom**, from the same count of pedal turns that moves the drawing
  (`RideMotion.pedals` on the phone and `_pedals` on the TV). So what is seen and what is heard are the same turn,
  at any cadence, and a pedal that stops stops the sound. 4 to 6 versions, with a very small random level and pitch.
- **Chain and cassette**: a smooth whirr under the strokes. Its level follows the effort (power as a part of the
  rider's FTP) and its pitch follows the cadence.
- **Freewheel**: the tick-tick-whirr of a bike rolling with no pedaling. It takes over from the strokes and the chain
  the moment the legs stop (the same rule that stops the avatar's pedaling) and it is the sound of "tucked and
  flying".
- **Air in the ears**: last and small, only above about 30 km/h, three loops that crossfade with speed. If a
  generated wind does not sound right, it is dropped, not turned up.

Level order inside the bike layer, from the loudest: strokes, chain, tyres, freewheel, air.

### 3.3 Events: things that happen

| Trigger | Sound |
|---|---|
| You pass a rider | A small roadside cheer and clapping (5 versions), louder for a race, panned toward the rider's side of the road |
| A rider passes you | A quick whoosh of wheels and air, panned across (5 versions) |
| Steep climb (7% and more) | Fans along the road with cowbells, in the Tour de France style, as a loop that fades in and out |
| Alpine meadow | Far cowbells of grazing cows now and then (4 versions) |
| Last 7% of a route | A waiting crowd that grows, then a finish roar when you cross the line |
| Finish | A short brass fanfare (3 seconds) and the roar |
| Start | Two short clear bike-bell rings |

### 3.4 The goat's voice

The goat is an old, gruff, quick-talking trainer who shouts encouragement and has a goat's cheek. He is an
original character with no name yet. The *feel* we want is a bossy, raspy, funny coach with a warm heart. He is not a
copy of any actor or film character: no such name goes into a prompt, no voice is cloned, and no catchphrase of
anybody else's is used. Lines come in three groups.

1. **The coach's words** (22 lines, one for each card in `lib/ui/coach.dart`). The card's big word stays on the screen
   and is not spoken.
2. **Riders going by**: 8 lines for passing someone, 8 for being passed (`lib/sound/goat_lines.dart`).
3. **Moments**: ride start, finish, a new best, a pause, and back from a pause (about 8 lines).

Rules: he never talks over himself, never says the same line twice in a row, and waits at least 6 seconds between
lines. He is clean enough for any age rating, with no names in his lines. Bleats (6 versions) are the goat's own
punctuation: before a line, or alone for a small thing.

## 4. How the sound moves with the ride

| Input | Does |
|---|---|
| Pedal turns (the avatar's crank) | A stroke sound at each half turn, on the beat of the drawing |
| Cadence and power | Chain whirr: its pitch follows the cadence, its level follows the effort |
| Pedaling stops | Strokes and chain fade out in 0.3 s and the freewheel fades in |
| Speed | Tyre hum level and pitch; air in the ears crossfades up; the ambience bed gets a little quieter and darker (a low-pass filter closes a bit) so that speed feels like speed |
| Slope up | At 7% and more the cowbell fans fade in; the chain is louder with the effort |
| Slope down, no pedaling | Freewheel; ambience drops a little; a tucked rider is a little louder in the air |
| Weather | Picks the bed (see 3.1) |
| Progress | The crowd grows from 93% to the line |
| Rider gaps | Cheer or whoosh when the sign of the gap changes, with a dead zone of 2 m |
| Pause | Everything fades out in half a second and does not stop dead |
| Where | The TV when it is connected, else the phone, as built |

## 5. How to get the sounds: options

### 5.1 Generating the sounds

Because of the 2026-12-17 decision, a one-time paid service is fine. The sounds are made once, shipped as files,
and the service is not used again.

| Option | What it gives | Cost | Watch out |
|---|---|---|---|
| **A. ElevenLabs, everything** *(chosen 2026-12-17)* | Sound effects from text, 0.1 to 30 s, with a seamless-loop setting, **and** the goat's voice from a written description (Voice Design) with acting tags such as [shouting], [laughs], [sarcastic] in the v3 and v4 models | The Creator plan: $22 a month, with 121,000 credits, and the pricing page showed a first month for $11 until December 29. Starter ($6, 30,000 credits) is too small. My estimate is about 85,000 credits for all of it | The free plan is for non-commercial use only: use it to listen to samples, then pay for the real run. Cancel after the month |
| **B. Stable Audio 2.5 for places + ElevenLabs for the goat's voice** | Longer beds (minutes, stereo) from Stability AI's hosted tool | Stable Audio Creator plan plus A | Two services and two sets of terms. It is built for music and enterprise use more than for sound effects: test before buying |
| **C. Real recordings by hand + ElevenLabs for the goat's voice** | The best realism for wind, birds and the crowd, from CC0 recordings on Freesound and similar sites | One ElevenLabs month for the goat's voice, bells and events | Freesound needs a login to download and OpenGameArt blocks my automatic reading, so **you** download about 20 files from my shopping list. Some sounds (an alpine cowbell fan crowd) are hard to find as CC0 |
| D. Local free models | Stable Audio Open for effects, Qwen3-TTS or Kokoro for voice, on this PC | Free | Not recommended: Stable Audio Open's terms do not allow free commercial use, quality is lower, and the voice was robotic |

**My advice: A, with a listening test first.** With A you do one sign-up, and one set of terms. Before paying, you
try five prompts on the free plan (see 7.1) and tell me whether it sounds right. If the wind or the crowd falls
short, we move those to C and keep A for the rest.

### 5.2 Playing the sounds

| Option | Good | Bad |
|---|---|---|
| **P1. `flutter_soloud`** *(recommended)* | MIT licence. Built on the miniaudio and SoLoud engines, used for games. Android, iOS, web and desktop. Gapless loops, volume fades, panning, speed and pitch changes, and filters on a sound. Many sounds at once with low delay | Native code to build (the build is checked in the first step). More to learn than a simple player |
| P2. `audioplayers` (used for the first try, removed 2026-12-17) | Simple | No filters, loose control of loops and pitch, delay on short sounds: not good enough for adaptive sound |
| P3. FMOD or Wwise | The industry's tools | Closed and not free for an open source app. No |
| P4. Write our own native player | Total control | Months of work for what P1 already does. No |

I will check the filters, buses and ducking of `flutter_soloud` on this project with a small test before building on
it. If something is missing, the fallback is a very small gain-and-pan layer of our own on top of it.

### 5.3 Who owns the sounds, and where they live

Read from ElevenLabs' own terms on 2026-12-17 (the Terms of Service and the sound effects exhibit, both dated
9 October 2026):

- You keep the rights in what you generate. **A paid plan** allows commercial use, and the sound effects exhibit names
  "games, applications" as allowed. **The free plan** is for non-commercial use only, so the listening test is for
  listening and nothing from it may ship.
- No credit to ElevenLabs is asked for in the parts read.
- **The catch:** the sound effects exhibit does not allow making the output available "as isolated audio files or
  samples, or as part of any sound, sample, effects, or music library". Raw files in a public repository would be
  exactly that. Built into the finished app is allowed.
- Voice audio had no such limit in what could be read, and Voice Design had no terms of its own there. Parts of the
  Terms were not read, so we treat the voice files the same way.
- Nothing was found about rights in downloaded files after the subscription ends. So: download everything during the
  paid month, and keep a copy.

So, decided: **the real sounds are never committed.** They live in `assets/soundpack` (kept out of git), and the apps
we build carry them. The code stays Apache 2.0 and public. Anyone who builds the app without the pack gets an app that
plays no sound; they can make their own pack from the sheet in section 8 and `tool/prepare_sounds.py`. The ffmpeg
placeholders were removed on 2026-12-17. The pack's own licence is written to
`assets/soundpack/README.md` by hand when it exists: made with ElevenLabs on a paid plan, for use in this app only.

## 6. What stays and what goes of the first try

Stays: the director's rules (when to cheer, when to talk, the gap between voices, ducking, the dead zone for riders
side by side), the choice of who plays (TV or phone), the settings storage, the tests, and the TV protocol.

Gone already (2026-12-17): all nine ffmpeg sounds, `tool/make_sounds.sh` and `audioplayers`. The director is reworked to drive buses, one-shot pools and
filters.

## 7. The plan

1. **Listening test** (you, free plan): 8 prompts from section 7.1, 15 minutes. You tell me if the quality is right.
2. **Real run** (you, one paid month, Creator): the full sheet in section 8, 2 to 3 takes of each. Save the sound
   effects in `C:\Users\niky\Documents\projects\sound-incoming\sfx` and the voice lines in `...\voice`, named
   by the ids. **Download everything during the month**: the paid credits and the workspace go back to Free when
   it ends. Generate the sounds again on the paid plan: nothing from the free test may ship.
3. **Preparing** (me): `tool/prepare_sounds.py` trims, levels each file to the loudness of its kind, checks the loop
   seams and encodes Ogg into `assets/soundpack`, with a manifest. It can be run again at any time.
4. **Engine** (me): move to `flutter_soloud`, buses, one-shot pools with random variation, filters, ducking. Tests
   with a fake player as before.
5. **Wiring** (me): the behaviours in section 4, on the phone and on the TV.
6. **Mixing on the devices** (you and me): phone speaker, earbuds, TV. The levels are set by ear, and the numbers in
   section 2 are written into the roadmap as the result.
7. **Sound screen** (me, after your pick of A, B or C from the drawings): on or off, volume, where it plays, and
   background, crowd and voice on their own.
8. **iPhone audio session** (me, when the iPhone version starts).

### 7.1 Listening test: eight prompts

The bike comes first: if these do not sound like a bike, nothing else matters.

1. Sound effect, 20 s, loop on: *Close-up recording of a road bike tyre rolling on rough asphalt, a steady continuous
   tyre hum with a fine crackle of tiny stones, microphone near the wheel, no wind, no voices, no music.*
2. Sound effect, 20 s, loop on: *Close-up of a bicycle chain running over the cassette and chainring under load, a
   smooth mechanical whirr with tiny clicks, microphone near the drivetrain, no wind, no voices, no music.*
3. Sound effect, 0.6 s, make it 4 times: *One single soft mechanical thunk of a bicycle crank and pedal turning,
   close-up, dry, no echo, no wind, no voice.* Check that the four are clean and short, with nothing before or after
   the thunk. If the service will not give one clean stroke, the bike layer moves to real recordings (see 5.1, C).
4. Sound effect, 30 s, loop on: *Open alpine meadow on a sunny day, gentle breeze in the grass, distant birdsong,
   a few insects, wide stereo, calm, no voices, no music, no traffic, realistic field recording.*
5. Sound effect, 3 s: *A small group of roadside spectators cheering and clapping as a cyclist rides past, outdoors,
   natural, no music.*
6. Sound effect, 4 s: *A spectator at the side of a mountain road ringing a handheld cowbell enthusiastically.*
7. Sound effect, 30 s, loop on: *Wind rushing past the ears of a road cyclist at 45 km/h, steady airflow around a
   helmet, no gusts, no whistling, no voices, realistic.* This one is for the last, small layer only.
8. Voice: see 8.4, with the line *[shouting] Come on, move those legs! You have to want it!*

## 8. The sheet to generate

File names are the ids the app uses. Take 2 to 3 takes of each and keep the names with a number (`pass_cheer_small_1`,
`_2`, …), best take first. "Loop on" means the service's seamless-loop setting.

### 8.1 Places (30 s, loop on, stereo)

| File | Prompt |
|---|---|
| `place_meadow_day` | Open alpine meadow on a sunny day, gentle breeze in the grass, distant birdsong, a few insects, wide stereo, calm, no voices, no music, no traffic, realistic field recording |
| `place_meadow_overcast` | Open alpine meadow under an overcast sky, soft low breeze, very few distant birds, calm and slightly dark, no voices, no music, realistic |
| `place_fog` | Quiet foggy mountain morning, muffled and close, faint dripping, almost no birds, no voices, no music |
| `place_night` | Quiet countryside at night, crickets, a soft breeze, one distant owl, no voices, no music |
| `place_rain_light` | Light rain on grass and leaves, steady, soft, outdoors, no thunder, no voices, no music |
| `place_rain_heavy` | Heavy steady rain on grass and leaves, outdoors, no thunder, no voices, no music |
| `place_snow` | Quiet snowy mountain air, muffled, a very faint wind, no voices, no music |
| `place_crowd_waiting` | A crowd waiting along a finish line of a cycling race, a murmur of voices, anticipation, no words clear, outdoors |
| `place_climb_fans` | Fans along a famous mountain climb of a cycling race, shouting and cheering, clapping, many cowbells, passing by constantly, outdoors, no music |

### 8.2 Bike (loops 30 s, loop on, mono or stereo; strokes are one-shots)

| File | Prompt |
|---|---|
| `bike_tyre_slow` | Close-up recording of a road bike tyre rolling slowly (15 km/h) on rough asphalt, a steady tyre hum with a fine crackle of tiny stones, microphone near the wheel, no wind, no voices, no music |
| `bike_tyre_fast` | Close-up recording of a road bike tyre rolling fast (40 km/h) on smooth asphalt, a steady higher tyre hum, microphone near the wheel, no wind, no voices, no music |
| `bike_chain` | Close-up of a bicycle chain running over the cassette and chainring under load, a smooth mechanical whirr with tiny clicks, microphone near the drivetrain, no wind, no voices, no music |
| `bike_freewheel` | Close-up of a road bike freewheel ticking and whirring while coasting, steady, microphone near the rear hub, no wind, no voices, no music |
| `pedal_stroke_1` … `_6` (0.6 s each) | One single soft mechanical thunk of a bicycle crank and pedal turning, close-up, dry, no echo, no wind, no voice |
| `air_30` | Wind rushing past the ears of a road cyclist at 30 km/h, steady airflow around a helmet, no gusts, no whistling, no voices |
| `air_45` | Wind rushing past the ears of a road cyclist at 45 km/h, steady airflow around a helmet, no gusts, no whistling, no voices |
| `air_60` | Wind rushing past the ears of a road cyclist at 60 km/h, steady strong airflow around a helmet, no whistling, no voices |

### 8.3 Events (one-shots, 5 versions each unless said)

| File | Length | Prompt |
|---|---|---|
| `bird_1` … `bird_8` | 3 s | One songbird phrase, sparse and natural, outdoors, a different species each: blackbird, finch, great tit, cuckoo, skylark, robin, wren, thrush |
| `cow_far_1` … `_4` | 5 s | Cowbells of grazing cows in the far distance on an alpine meadow, slow and soft |
| `cowbell_hand_1` … `_4` | 3 s | A spectator at the side of a mountain road ringing a handheld cowbell enthusiastically |
| `pass_cheer_small_1` … `_5` | 3 s | A small group of roadside spectators cheering and clapping as a cyclist rides past, outdoors, natural, no music |
| `pass_cheer_big_1` … `_3` | 4 s | A big roadside crowd cheering loudly and clapping as a cyclist rides past, whistles, outdoors, no music |
| `passed_whoosh_1` … `_5` | 1.5 s | A road cyclist overtaking at speed, quick whoosh of air and wheels from left to right, no voice |
| `thunder_1` … `_3` | 6 s | Far rolling thunder over mountains, distant and low, no rain |
| `finish_roar` | 12 s | Crowd cheering and clapping wildly at the finish line of a cycling race, whistles and cowbells, outdoors, no music |
| `finish_fanfare` | 3 s | A short triumphant brass fanfare, bright, comic and cheerful |
| `start_bell_1` … `_2` | 1.5 s | Two short clear rings of a bicycle bell |
| `goat_1` … `goat_6` | 1.5 s | A goat bleating, cheeky and comic, close, one bleat |

### 8.4 The goat (voice)

How to make the voice and the lines, step by step, with three descriptions to try and a preview text:
**`docs/goat-voice-guide.md`**. In short: make one voice with Voice Design (Voices → My Voices → Add a new voice →
Voice Design), pick one of the three it offers, save it, and use that one voice for every line, with the newest model
and tags such as [shouting], [laughs] and [sarcastic]. Do not name any person or character in the description, and do
not upload a sample of anyone's voice.

Every line, with the file name it must have, is in `docs/goat-lines.md`. You paste the words, and save each take
under its id with a number after it (`strong-legs-today_1`).

## 9. Open questions

- Which generation route: A, B or C (section 5.1)?
- (Answered: no for the sound effects, so the pack stays out of git; see section 5.3.)
- The settings screen: A, B or C from the drawings.
