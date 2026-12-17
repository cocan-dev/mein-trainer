#!/usr/bin/env bash
# Makes the placeholder sounds of the app from nothing but ffmpeg: no sample is
# copied from anywhere, so there is nothing to credit. Run it from the repo root.
# Better recorded sounds can replace any file of the same name later.
set -euo pipefail
out=assets/sounds
mkdir -p "$out"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
F="ffmpeg -loglevel error -y"
R=16000

# Makes a loop with no seam: the second half goes first, and the two halves
# are blended where they now meet.
loop() { # name, input file
  $F -i "$2" -filter_complex \
    "[0:a]asplit[a][b];[a]atrim=0:4,asetpts=N/SR/TB[h1];[b]atrim=4:8,asetpts=N/SR/TB[h2];[h2][h1]acrossfade=d=1:c1=tri:c2=tri" \
    -ar $R -ac 1 -c:a pcm_s16le "$out/$1.wav"
}

# Wind: pink noise with the top and the bottom taken off.
$F -f lavfi -i "anoisesrc=c=pink:r=$R:d=8:a=0.9" -af "highpass=f=120,lowpass=f=2400,volume=2.2" "$tmp/wind.wav"
loop wind "$tmp/wind.wav"

# Road and chain: a low rumble with a slow wobble.
$F -f lavfi -i "anoisesrc=c=brown:r=$R:d=8:a=0.9" -af "lowpass=f=420,highpass=f=40,tremolo=f=2:d=0.25,volume=1.5" "$tmp/hum.wav"
loop hum "$tmp/hum.wav"

# Rain: a hiss that is a little uneven.
$F -f lavfi -i "anoisesrc=c=white:r=$R:d=8:a=0.5" -af "highpass=f=900,lowpass=f=7000,tremolo=f=9:d=0.18,volume=0.8" "$tmp/rain.wav"
loop rain "$tmp/rain.wav"

# Crowd: a murmur with the pitch of voices, swelling like a wave.
$F -f lavfi -i "anoisesrc=c=pink:r=$R:d=8:a=0.9" -af "bandpass=f=900:w=1.4,tremolo=f=3.1:d=0.35,volume=3" "$tmp/crowd.wav"
loop crowd "$tmp/crowd.wav"

# Birds: short rising chirps, two kinds, at times that repeat every 8 seconds.
$F -f lavfi -i "aevalsrc='0.35*sin(2*PI*t*(3400+1600*sin(2*PI*14*t)))*lt(mod(t,2),0.09)*sin(PI*mod(t,2)/0.09)+0.3*sin(2*PI*t*(2600+900*sin(2*PI*9*t)))*lt(mod(t+0.7,2.6666667),0.14)*sin(PI*mod(t+0.7,2.6666667)/0.14)':s=$R:d=8" "$tmp/birds.wav"
$F -i "$tmp/birds.wav" -ar $R -ac 1 -c:a pcm_s16le "$out/birds.wav"

# A cowbell: two tones that ring out, three strikes.
$F -f lavfi -i "aevalsrc='0.5*(sin(2*PI*560*t)+0.7*sin(2*PI*845*t))*exp(-9*mod(t,0.42))*lt(t,1.26)':s=$R:d=1.4" -ar $R -ac 1 -c:a pcm_s16le "$out/cowbell.wav"

# A cheer: the crowd swells and falls away.
$F -f lavfi -i "anoisesrc=c=pink:r=$R:d=2.2:a=0.9" -af "bandpass=f=1100:w=1.6,tremolo=f=6:d=0.4,afade=t=in:d=0.5,afade=t=out:st=1.2:d=1,volume=3.5" -ar $R -ac 1 -c:a pcm_s16le "$out/cheer.wav"

# A whoosh for a rider who goes by.
$F -f lavfi -i "anoisesrc=c=white:r=$R:d=0.9:a=0.8" -af "bandpass=f=1500:w=2,afade=t=in:d=0.4,afade=t=out:st=0.4:d=0.5,volume=2" -ar $R -ac 1 -c:a pcm_s16le "$out/whoosh.wav"

# A goat's bleat: a buzzing note that wobbles.
$F -f lavfi -i "aevalsrc='0.5*(2*mod(t*(330+25*sin(2*PI*26*t))+0.5*sin(2*PI*5*t),1)-1)*sin(PI*t/0.9)':s=22050:d=0.9" -af "bandpass=f=1100:w=1.5,volume=1.4" -ar 22050 -ac 1 -c:a pcm_s16le "$out/bleat.wav"

ls -l "$out"
