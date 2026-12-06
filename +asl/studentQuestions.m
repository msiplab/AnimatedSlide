function [steps, msgs] = studentQuestions(slideText, steps, cfg, prog)
% STUDENTQUESTIONS  サブが学生の代わりに質問する (cfg.buddyAsks): メインが自分で話し、サブが数枚ごとに質問する
%
%   [steps, msgs] = asl.studentQuestions(slideText, steps, cfg)
%
%   cfg.studentEvery 枚ごと (2 枚目から) に、そのスライドの最後の段階で質問する @cue
%   (say=質問, expr=thinking, act=raise) を steps(k).cues に足す。段階の無いスライドは段階を 1 つ増やして
%   そこで質問する (Space を 1 回押すと聞いてくる)。質問の声はこのあと asl.preSynthesize が合成する。
%   質問文は Ollama (cfg.companionModel → cfg.llmModel → PC にある最小のモデル) があればスライドの題と本文から
%   キャラクターの性格で作り、無ければ定型文。Ollama は localhost だけ。

arguments
    slideText struct
    steps struct
    cfg struct
    prog = []
end
if isempty(prog), prog = @(varargin) []; end
msgs = strings(0, 1);
every = 2;
if isfield(cfg, "studentEvery") && ~isempty(cfg.studentEvery), every = max(1, round(cfg.studentEvery)); end
n = numel(steps);
lang = "ja"; if isfield(cfg, "audioLang"), lang = string(cfg.audioLang); end

% キャラクターの性格 (口調に使う)
name = "ミッピー"; personality = "";
try
    c = asl.loadCharacter(asl.roleChar(cfg));
    if isfield(c, "nicknames") && ~isempty(c.nicknames), name = string(c.nicknames(1)); else, name = string(c.name); end
    if isfield(c, "personality"), personality = string(c.personality); end
catch
end
if isfield(cfg, "charPersonality") && strlength(cfg.charPersonality) > 0, personality = string(cfg.charPersonality); end   % プロジェクトで上書き

% LLM
url = "http://localhost:11434"; if isfield(cfg, "ollamaUrl") && strlength(cfg.ollamaUrl) > 0, url = string(cfg.ollamaUrl); end
model = "";
if isfield(cfg, "llmModel") && strlength(cfg.llmModel) > 0, model = string(cfg.llmModel);              % 設定タブの［LLM のモデル名］が先 (画面の説明のとおり)
elseif isfield(cfg, "companionModel") && strlength(cfg.companionModel) > 0, model = string(cfg.companionModel); end   % 空なら相棒のタブのモデル
useLlm = false;
try
    [names, ok] = asl.ollamaModels(url);
    if ok && ~isempty(names)
        if strlength(model) == 0 || ~ismember(model, names), model = names(1); end
        useLlm = true;
    end
catch
end
if ~useLlm, msgs(end+1) = "Ollama が無いので、学生役の質問は定型文にします (Ollama を入れると、スライドの内容に合わせた質問になります)。"; end

if lang == "en"
    templates = ["Could you explain ""%s"" a little more?", "When do we use %s?", "What should we be careful about with %s?", "Sorry, what does ""%s"" mean?"];
    sys = sprintf("You are a student named %s listening to a lecture. Personality: %s Ask the lecturer exactly one short, honest question (at most 15 words) about the slide. Reply with the question only.", name, personality);
else
    templates = ["「%s」って、どういうことですか？", "%s は、どんなときに使うんですか？", "質問です！%s で気をつけることは何ですか？", "%s のところ、もう少しくわしく教えてください！"];
    sys = sprintf("あなたは発表を聞いている学生「%s」です。性格: %s スライドの内容について、講師に聞きたい素朴で短い質問を 1 つだけ、日本語で 40 字以内で書いてください。質問文だけを返し、前置きや説明は書かないでください。", name, personality);
end

j = 0;
for k = 2:n
    if mod(k - 2, every) ~= 0, continue; end
    if hasQuestion(steps(k).cues), continue; end      % 台本に質問 (@cue … say="…" act=raise) を書いたスライドはそれを使う
    prog(k, n, "学生役の質問を作っています…");
    title = ""; body = "";
    if numel(slideText) >= k
        title = string(slideText(k).title); body = strjoin(string(slideText(k).body), " ");
    end
    if strlength(strtrim(title + body)) == 0, continue; end
    q = "";
    if useLlm
        try
            q = askLlm(model, url, sys, sprintf("スライドの題: %s\n本文: %s", title, extractBefore(body + blanks(600), 601)));
        catch err
            msgs(end+1) = "Ollama への問い合わせに失敗したので、定型文にします: " + err.message; %#ok<AGROW>
            useLlm = false;
        end
    end
    if strlength(q) == 0
        j = j + 1;
        key = strtrim(title); if strlength(key) == 0, key = "ここ"; end
        q = string(sprintf(templates(mod(j - 1, numel(templates)) + 1), key));
    end
    if steps(k).nSteps == 0, steps(k).nSteps = 1; end
    steps(k).cues{end+1} = struct(step=steps(k).nSteps, args=struct(say=q, expr="thinking", act="raise", mode="both"));
end
end

function tf = hasQuestion(cues)
% 台本に書いた質問 (@cue … say="…" act=raise)。ただのひとこと (say だけ) は質問と見なさない
tf = false;
for i = 1:numel(cues)
    a = cues{i}.args;
    if isfield(a, "say") && strlength(string(a.say)) > 0 && isfield(a, "act") && string(a.act) == "raise", tf = true; return; end
end
end

function q = askLlm(model, url, sys, prompt)
if exist("ollamaChat", "file") == 2
    chat = ollamaChat(model, sys, Endpoint=regexprep(url, '^https?://', ''));
    raw = string(generate(chat, prompt));
else
    body = struct(model=model, stream=false, messages={{struct(role="system", content=sys), struct(role="user", content=prompt)}}, ...
        options=struct(temperature=0.6, num_predict=80), keep_alive="30m");
    r = webwrite(url + "/api/chat", body, weboptions(MediaType="application/json", Timeout=90));
    raw = string(r.message.content);
end
q = asl.cleanReply(raw, 60);
q = regexprep(q, '^["「]|["」]$', '');
end
