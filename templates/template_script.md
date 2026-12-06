<!-- AnimatedSlide の台本のひな形
     使いかた: スライドの PDF と同じフォルダに「<PDF の名前>_script.md」という名前で写します
               (例: lecture.pdf なら lecture_script.md)。アプリで PDF を選ぶと、この台本も読み込みます。
     書きかた:
       # slide 番号          … ページの区切り (PDF のページ番号)
       ふつうの行             … セリフ (発表者が話す。代理モードではキャラクターが読む)
       [*語]                 … スライド上のその語をポインタで指す「段階」(Space / → で送る)。スライドに実際にある語を書く
       [*読み|語]            … 「読み」を読み、スライド上の「語」を指す
       [*0.5,0.4]・[*-]       … 位置を直接指す・ポインタを消す
       @char 名前 位置        … キャラクター (msip right / left / center / outright、scale=0.4 で大きさ)
       @expr 表情             … neutral happy surprised thinking sad excited confused mischievous shy proud oops
       @say セリフ mode=…     … スライドに入ったときのセリフ (tts = 声 / bubble = 吹き出し / both)
       @cue mark:N …          … N 番目の [*語] で表情・しぐさ (act=point / nod / wave / hop …、say="…")
       @en                    … ここから下は英語のセリフ (字幕・英語の声)
     この注釈の中は読まれません (セリフにも字幕にもなりません)。 -->

# slide 1
@char msip right
@expr happy
@say よろしくね！ mode=bubble
これから、発表の題について発表します。よろしくお願いします。

# slide 2
今日は、まず[*背景]を説明し、つぎに[*方法]、最後に[*結果]を紹介します。
@cue mark:1 expr=thinking act=point
@cue mark:3 expr=happy act=nod

# slide 3
@expr thinking
ここに、このスライドのセリフを書きます。[*キーワード]を角かっこで囲むと、ポインタがその語を指します。
@cue mark:1 act=point say="ここが大事！"

# slide 4
@expr proud
[*まとめ]です。ご清聴ありがとうございました。
@cue mark:1 act=wave
@en
That's the summary. Thank you for your attention.
