<!-- AnimatedSlide script template (English)
     How to use: copy this file next to your slide PDF as "<PDF name>_script.md"
                 (e.g. lecture_script.md for lecture.pdf). When you choose the PDF in the app, this script is read too.
     In the app, open the Settings tab and set
       Audio language = English (read the English narration)   … pointer search and narration use the English lines
       Subtitle language = English                              … subtitles in proxy mode (S toggles)
     Syntax:
       # slide N             … page break (page number in the PDF)
       @en                   … the following lines are English (write it at the top of every slide)
       plain lines           … narration (the presenter speaks; in proxy mode the character reads it)
       [*word]               … a "step" that points at that word on the slide (Space / → advances). Use a word that is on the slide
       [*reading|word]       … say "reading", point at "word" on the slide
       [*0.5,0.4] / [*-]     … point at a position / hide the pointer
       @char name position   … character (msip right / left / center / outright; scale=0.4 for size)
       @expr expression      … neutral happy surprised thinking sad excited confused mischievous shy proud oops
       @say text mode=…      … what the character says on entering the slide (tts = voice / bubble = balloon / both)
       @cue mark:N …         … expression and gesture at the N-th [*word] (act=point / nod / wave / hop …, say="…")
     Nothing inside this comment is read (it never becomes narration or subtitles). -->

# slide 1
@en
@char msip right
@expr happy
@say Nice to meet you! mode=bubble
I will talk about the title of this presentation.

# slide 2
@en
Today I will first explain the [*background], then the [*method], and finally the [*results].
@cue mark:1 expr=thinking act=point
@cue mark:3 expr=happy act=nod

# slide 3
@en
@expr thinking
Write the narration for this slide here. Enclose a [*keyword] in square brackets and the pointer points at it.
@cue mark:1 act=point say="This is important!"

# slide 4
@en
@expr proud
That's the [*summary]. Thank you for your attention.
@cue mark:1 act=wave
