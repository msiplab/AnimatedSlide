function [kind, reply, expr, act] = companionQuick(text, lang)
% COMPANIONQUICK  相棒が LLM を使わずにすぐ返す決まった反応
%
%   [kind, reply, expr, act] = asl.companionQuick("難しい…", "ja")
%
%   kind : "encourage" (「難しい」「よくわからない」→ 励ます) / "praise" (「よくわかった」→ さすが)
%          / "exam" (テストに出る問題を聞かれた → LLM で一緒に悩む。reply は LLM が使えないときの言葉) / "" (該当なし)
%   reply は数種類から順に変える (同じ言葉ばかりにならないように)。expr / act はそのときの表情と動作。

arguments
    text string
    lang string = "ja"
end
persistent counter
if isempty(counter), counter = 0; end
t = lower(strtrim(text));
kind = ""; reply = ""; expr = ""; act = "";
if lang == "en"
    enc = ["It's okay, everyone finds this hard at first. Let's look at it again slowly!", "That's a tough one, but you've come this far. Let's work through it together!", "It's fine not to get it yet. Ask me anything, we'll figure it out."];
    pra = ["Great job! You've got it!", "Wonderful, you understood it! Keep it up!", "Excellent! You might be faster than me!"];
    exa = ["Hmm, the exam... The key parts of this slide look important. Let's think it through together!", "Good question! Let's figure out together what matters most here."];
    isEnc = contains(t, ["difficult", "hard", "don't understand", "dont understand", "confus", "lost", "no idea"]);
    isPra = contains(t, ["i understand", "i get it", "got it", "makes sense", "understood", "i see"]);
    isExam = contains(t, ["exam", "test", "quiz"]) && contains(t, ["question", "problem", "on the", "come", "appear", "?"]);
else
    enc = ["大丈夫、最初はみんなそうだよ。もう一回ゆっくり見てみよう！", "むずかしいよね。でもここまで来たのがすごい。一緒にやろう！", "わからないところは聞いていいんだよ。ぼくも一緒に考えるから！", "うん、ここはむずかしいところ。ひとつずつ行こう！"];
    pra = ["さすが！その調子！", "やったね！よくわかったね！", "さすが〜。ぼくより早いかも！", "すごい、ばっちりだね！"];
    exa = ["うーん、テストかあ…。このスライドの大事なところが出そうだよね。一緒に考えよう！", "いい質問！どこが大事か、一緒に悩んでみよう。", "テストに出そうなところ…ぼくも気になる。一緒に整理しよう！"];
    isEnc = contains(t, ["難しい", "むずかしい", "よくわからない", "よく分からない", "わからない", "分からない", "わかんない", "難しすぎ", "ついていけない"]);
    isPra = contains(t, ["よくわかった", "よく分かった", "わかった", "分かった", "理解した", "理解できた", "なるほど", "できた"]) & ~isEnc;
    isExam = contains(t, ["テスト", "試験", "期末", "中間"]) & contains(t, ["出る", "出そう", "出題", "問題", "出ます", "どこ", "何が", "なにが"]);
end
if isPra
    kind = "praise"; list = pra; expr = "excited"; act = "cheer";
elseif isEnc
    kind = "encourage"; list = enc; expr = "happy"; act = "nod";
elseif isExam
    kind = "exam"; list = exa; expr = "thinking"; act = "tilt";
else
    return
end
counter = counter + 1;
reply = list(mod(counter - 1, numel(list)) + 1);
end
