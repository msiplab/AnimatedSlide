# slide 1
@char msip
@say こんにちは。今日はよろしくお願いします。 mode=both
これは AnimatedSlide のデモです。[*スライドとキャラクター]が同じ画面で動き、[*発表者がキーで送ります]。
@cue mark:1 expr=happy act=wave

# slide 2
@expr thinking
画像復元では、[*観測モデル]を立ててから、[*正則化]で解を安定にします。
@cue mark:2 say="ここが肝心です" expr=surprised

# slide 3
ウェーブレット変換は[*多重解像度の表現]です。[*しきい値処理]で雑音を落とします。

# slide 4
[*PSNR と SSIM]で評価し、[*σ を変えて]比べます。
@chart id=psnr kind=line data=sweep.csv x=sigma y=提案法,従来法 build=series from=1 at=0.52,0.30,0.44,0.55 xlabel=σ ylabel=PSNR title="PSNR vs σ"
@cue step:3 act=nod say="提案法が高いですね"

# slide 5
@say ありがとうございました！ mode=bubble
まとめです。[*-]