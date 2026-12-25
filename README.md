# Cuff Coach

I'm a critical care nurse. Cuff Coach is a phone app and a 3D-printed clip that coach blood pressure cuff setup, for someone taking their own blood pressure at home alone.

The first version checks 1 thing: how high the cuff sits.

This week I made my first 3D print ever. It's a clip that hooks over the edge of the cuff and carries a printed code the phone's front camera can find. Then I got the app running on my iPhone.

My first timed run caught the code in 37 of 289 frames. I moved my arm out to the side, like an airplane, and held still. The next day it caught 302 of 302. Reaching forward is still the weak spot, at 118 of 218.

The app also gives a first rough number for how far the cuff sits above or below my shoulders. Low, middle and high arm positions gave 3 different numbers.

It takes no blood pressure reading, and I'm making no accuracy claims. This is 1 person, 1 cuff and 3 days. The camera picture stays on the phone and nothing is saved.

Next I'm printing a smaller clip, because the first one is hard to put on with 1 hand.

## Marker sheet

[marker-sheet-50mm.pdf](marker-sheet-50mm.pdf) has the 50 mm code. Print it at 100% and check the 100 mm line with a ruler.

## Clip motion

[clip-motion/](clip-motion/) has a small program for the clip: red when it's moving, blue when it's still. Still does not mean the cuff is in place. The deciding is tested on a laptop; it has not run on the board yet.

## App logic

[app-logic/](app-logic/) has the plain math behind the phone app, with 37 tests. The camera and screen code are not in this repository.
