# How to make the goat's voice

For the person doing the generating. Written from ElevenLabs' own guides (Voice Design and prompting), read on
2026-12-17. Where the guides say nothing, this says so.

The goat is an original character, a gruff old trainer: raspy, quick, bossy, funny, with a warm heart. Do not put the
name of any person or film character in any prompt, and do not upload anybody's voice.

## Part 1: make the voice once (Voice Design)

1. In ElevenLabs open **Voices → My Voices → Add a new voice → Voice Design**.
2. Paste a **voice description** (below).
3. Paste a **preview text** (below). Make it long: the guide says longer text gives a steadier, livelier voice, and
   short texts sound abrupt. The preview costs a few credits, charged once for all three samples.
4. **Guidance scale**: start at 30%. Higher follows your words more strictly, lower is more free. If the voice is
   not raspy enough, go up to 40%.
5. Press **Generate**. You get **three** voices. Listen to all three. Pick the one that is clear, funny and not too
   sweet. Save it, and call it "Goat". It uses one of your voice slots.
6. **Use only this one saved voice for every line.** A new design for each line gives a different goat each time.

### The description: what to say and what not to say

The guide's pattern is: language and place, gender and age, audio quality, a short persona, two or three emotion
words, and one or two sentences about voice and pace. Short works too.

Say these things: *Native English. Male, 60 to 70. Broadcast quality. Persona: …. Emotion: …. A raspy, gravelly voice,
quick, punchy rhythm.*

Do not:
- name a person or a character;
- write "accent" when you mean the *way he talks* (say "rhythm" or "delivery"); if you want an accent say "thick", not
  "strong";
- use effect words such as echo, reverb, phone or tape. They make a bad recording, not a character;
- ask for loudness with a slider. The loudness slider is gone in the newest version. Say "shouting" in the words.

### Three descriptions to try (one at a time, each makes three voices)

**1. The gruff veteran** *(start here)*

> Native English. Male, 60 to 70. Broadcast quality. Persona: gruff veteran cycling coach. Emotion: bossy, cheeky,
> warm underneath. A raspy, gravelly voice with a quick, punchy rhythm, always shouting encouragement with a lot of
> energy.

**2. The mountain trickster**

> Native English. Male, 55 to 65. Broadcast quality. Persona: old mountain trainer who laughs at his own jokes.
> Emotion: playful, sarcastic, proud. A hoarse, scratchy voice, fast and bouncy delivery, a cheeky comic edge, shouting
> and chuckling.

**3. The hype coach**

> Native English. Male, 40 to 50. Broadcast quality. Persona: relentless, funny spin class instructor. Emotion:
> hyped-up, impatient, kind. A deep raspy voice, very fast, shouting every sentence with a grin.

### The preview text (paste as it is)

> Come on, come on, come on! Legs up, let's go! You call that pedaling? [laughs] I have seen sleepy cows with more
> spark. Steady now... find your rhythm. Every climb ends, this one too! And when you pass somebody, you wave
> goodbye, you hear me? Now give me everything you have!

## Part 2: make the lines

1. Open **Text to Speech**, choose the saved voice "Goat" and the newest model (Eleven v4; Eleven v3 works too, and
   the same tags work in both).
2. Paste one line from `docs/goat-lines.md`, and **generate 2 or 3 takes**. Each take sounds a little different.
   Keep the best two.
3. **Download** each as MP3 (the default; the paid plan has better quality options) and save it as
   `<id>_1.mp3`, `<id>_2.mp3` in `C:\Users\niky\Documents\projects\sound-incoming\voice`. The id is in the first
   column of `docs/goat-lines.md`.
4. Speed is a setting from 0.7 to 1.2. Leave it at 1.0, and try 1.1 if he sounds sleepy.

### Acting the line

The model reads brackets as *direction*, not as words, and it answers to punctuation:

| You write | You get |
|---|---|
| `[shouting] Come on!` | a shout |
| `[laughs]`, `[sarcastic]`, `[excited]`, `[sighs]`, `[whispers]` | that feeling, on that spot |
| `…` (three dots) | a pause with weight |
| `GO` in capitals | more stress on that word |
| `!` | more energy |

Put the tag at the front of the line, one tag is enough: `[shouting] Don't stop now. Your legs are warm.`
The guide lists `[shouting]`, `[laughs]`, `[sarcastic]`, `[excited]`; the older `[shouts]` may also work.
If the voice sounds flat, add a tag or capitals. If it sounds like too much, remove them. Some tags are less steady
from voice to voice, so judge by ear. (The guides do not describe the stability setting, so leave it where it is first.
If the app shows one, lower means more lively and higher means more even.)

### What good sounds like

- You can understand every word the first time.
- It is funny, and not mean.
- Two takes of the same line are different, but the same goat.
- It does not sound like an advertisement. A coach is hoarse, not smooth.
- The voice stays the same across ten different lines.

## Part 3: the same trick for sound effects

A good sound effect prompt says: **what it is, how close the microphone is, what to leave out, how long.**

- *What:* "a road bike tyre rolling on rough asphalt".
- *Close:* "close-up, microphone near the wheel" (for a place, "wide stereo, realistic field recording").
- *Leave out:* always end with "no wind, no voices, no music" and whatever else likes to sneak in. A cyclist prompt
  brings wind; a crowd prompt brings music.
- *Length and loops:* for a place or a loop, 20 to 30 seconds with the **loop** setting on. For a single sound, 0.5 to
  4 seconds.
- Make 3 to 4 and keep the best. Asking for the same sound twice gives two different takes.
- If a prompt keeps giving the wrong thing, say it *plainer*, not longer. Words like "realistic" help, and more
  adjectives do not.
