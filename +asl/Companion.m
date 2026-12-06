classdef Companion < handle
    % COMPANION  相棒: 発表者の言葉 (文字入力か音声認識) に、キャラクターが LLM で返事をする
    %
    %   C = asl.Companion(cfg, Presenter=P, Timeline=tl)
    %   C.ask("このスライドの要点は？")        % 文字で話しかける → 返事が来たら吹き出し (と声)
    %   C.hearAudio(y, fs)                      % 音声の切れ端 → 文字起こし (whisper.cpp) → hear
    %   C.hear(text)                            % 発表者の発言 (文字)。名前で呼ばれた・質問なら ask、ほかは文脈に残す
    %   C.tick()                                % 背景の仕事 (文字起こし・LLM・音声合成) の結果を取り込む。timer から 10 Hz で呼ぶ
    %   C.setSlide(k)                           % 今のスライド (返事の手がかり)
    %   C.OnReply = @(text, info) ...          % 返事が出たとき
    %
    %   PC の中だけで動く: LLM は Ollama (localhost) だけ、文字起こしは whisper.cpp、音声合成はローカルのエンジン。
    %   発言の本文はログに出さない (件数と秒数だけ。アプリが cfg.companionLogText を見て本文を出すか決める)。

    properties
        Presenter = []                % 発表窓 (返事を吹き出し・声で出す。後から差し替えられる)
    end
    properties (SetAccess = private)
        Cfg
        Timeline = []
        Slide double = 1
        CharName string = "キャラクター"
        Nicknames string = strings(1, 0)   % 愛称 (character.json の nicknames。名前で呼ばれた判定に使う)
        Model string = ""
        Sys string = ""
        MaxChars double = 60
        History = strings(0, 2)       % [誰, 文] (直近 6 往復)
        Heard = strings(0, 1)         % 発表者の直近の発言 (手がかり。最新 5 件)
        Jobs = {}                     % {kind, AsyncFuture, info}
        Voice                         % キャラクターの声の設定 (asl.charVoiceConfig)
        VoiceTool string = ""
        LiveCount double = 0
        Stats = struct(asked=0, replied=0, heard=0, asrSec=0, llmSec=0, ttsSec=0)
        Busy logical = false
    end
    properties
        OnReply = []                  % @(text, info)
        OnStatus = []                 % @(msg)。状態の表示
        OnHeard = []                  % @(text) 音声認識の結果 (UI に出すかは呼ぶ側の判断)
    end

    methods
        function obj = Companion(cfg, opts)
            arguments
                cfg struct
                opts.Presenter = []
                opts.Timeline = []
                opts.CharName string = ""
                opts.Nicknames string = strings(1, 0)
            end
            obj.Cfg = cfg;
            obj.Presenter = opts.Presenter;
            obj.Timeline = opts.Timeline;
            if isempty(obj.Timeline) && ~isempty(obj.Presenter), obj.Timeline = obj.Presenter.Timeline; end
            name = opts.CharName;
            if strlength(name) == 0 && ~isempty(obj.Timeline) && isfield(obj.Timeline, "characters")
                try
                    ids = string(fieldnames(obj.Timeline.characters));
                    cid = ids(1);
                    if isfield(obj.Timeline, "config") && isfield(obj.Timeline.config, "character")
                        c2 = matlab.lang.makeValidName(string(obj.Timeline.config.character));
                        if ismember(c2, ids), cid = c2; end
                    end
                    name = string(obj.Timeline.characters.(cid).name);
                catch
                end
            end
            if strlength(name) == 0, name = "キャラクター"; end
            obj.CharName = name;
            obj.Nicknames = opts.Nicknames;
            personality = "";
            if strlength(asl.roleChar(cfg)) > 0
                try
                    c = asl.loadCharacter(asl.roleChar(cfg));
                    if isempty(obj.Nicknames) && isfield(c, "nicknames"), obj.Nicknames = string(c.nicknames(:))'; end
                    if isfield(c, "personality"), personality = string(c.personality); end
                catch
                end
            end
            if isfield(cfg, "charPersonality") && strlength(cfg.charPersonality) > 0, personality = string(cfg.charPersonality); end   % プロジェクトで上書き
            obj.Model = obj.pickModel();
            style = "friendly"; if isfield(cfg, "companionStyle"), style = string(cfg.companionStyle); end
            [obj.Sys, obj.MaxChars] = asl.companionRules(name, cfg.audioLang, style, personality);
            [obj.Voice, obj.VoiceTool] = asl.charVoiceConfig(cfg);
            if isfield(cfg, "sayMode") && cfg.sayMode == "bubble", obj.VoiceTool = ""; end
            if isfield(cfg, "companionVoice") && ~cfg.companionVoice, obj.VoiceTool = ""; end     % 設定「返事を声でも出す」が off なら吹き出しだけ
        end

        function setSlide(obj, k)
            obj.Slide = k;
        end

        function ask(obj, text)
            % 文字で話しかける。返事は背景で作り、tick で受け取る
            text = strtrim(string(text));
            if strlength(text) == 0, return; end
            if strlength(obj.Model) == 0
                obj.status("Ollama のモデルがありません (Ollama を起動し、ollama pull qwen2.5:7b などで入れてください)。");
                return
            end
            obj.Stats.asked = obj.Stats.asked + 1;
            obj.History(end+1, :) = ["user", text];
            if size(obj.History, 1) > 12, obj.History = obj.History(end-11:end, :); end
            % 決まった反応: 「難しい」→ 励ます、「よくわかった」→ さすが、テストに出る問題 → 一緒に悩む
            [kind, quick, expr, act] = asl.companionQuick(text, obj.Cfg.audioLang);
            if ismember(kind, ["encourage", "praise"])
                F = asl.AsyncFuture(@asl.Companion.quickWorker, 2, quick, obj.Voice, obj.VoiceTool ~= "");
                obj.Jobs{end+1} = {"reply", F, struct(text=text, expr=expr, act=act)};
                obj.Busy = true;
                obj.react(expr, "");
                return
            end
            prompt = obj.buildPrompt(text);
            if kind == "exam"
                if obj.Cfg.audioLang == "en"
                    prompt = prompt + newline + "(The student is asking what may be on the exam. Do not just give an answer: think it through together, point to what looks important on this slide, and encourage them.)";
                else
                    prompt = prompt + newline + "(学生がテストに出る問題を聞いています。答えを言い切らず、一緒に悩む。このスライドで大事そうなところを挙げ、励ます)";
                end
                expr = "thinking"; act = "tilt";
            else
                expr = "happy"; act = "";
            end
            F = asl.AsyncFuture(@asl.Companion.replyWorker, 2, obj.Sys, prompt, obj.Model, obj.Cfg.ollamaUrl, ...
                obj.Voice, obj.VoiceTool ~= "", obj.MaxChars);
            obj.Jobs{end+1} = {"reply", F, struct(text=text, expr=expr, act=act)};
            obj.Busy = true;
            obj.status("考えています… (" + obj.Model + ")");
            obj.react("thinking", "tilt");
        end

        function hear(obj, text)
            % 発表者の発言 (音声認識の結果)。名前で呼ばれた・質問の形なら返事をする。ほかは手がかりに残す
            text = strtrim(string(text));
            if strlength(text) == 0, return; end
            obj.Stats.heard = obj.Stats.heard + 1;
            obj.Heard(end+1) = text; if numel(obj.Heard) > 5, obj.Heard = obj.Heard(end-4:end); end
            if ~isempty(obj.OnHeard), obj.OnHeard(text); end
            called = obj.calledByName(text);
            question = endsWith(text, ["？", "?", "か", "か。", "かな", "でしょうか"]) || contains(text, ["どう思", "教えて", "説明して", "何ですか", "なんですか"]);
            feeling = strlength(asl.companionQuick(text, obj.Cfg.audioLang)) > 0;   % 「難しい」「よくわかった」などにも反応する
            if called || question || feeling
                obj.ask(text);
            else
                obj.react("", "nod");                 % 相づち (LLM は使わない)
            end
        end

        function hearAudio(obj, y, fs)
            % 音声の切れ端を背景で文字起こしし、終わったら hear
            if isempty(y), return; end
            work = asl.privateTmp();
            F = asl.AsyncFuture(@asl.Companion.asrWorker, 2, y, fs, obj.Cfg, work, obj.Cfg.audioLang);
            obj.Jobs{end+1} = {"asr", F, struct(sec=numel(y) / fs)};
            obj.status(sprintf("聞き取っています… (%.1f 秒)", numel(y) / fs));
        end

        function n = tick(obj)
            % 背景の仕事の結果を取り込む。返した件数を返す
            n = 0;
            keep = true(1, numel(obj.Jobs));
            for i = 1:numel(obj.Jobs)
                j = obj.Jobs{i}; kind = j{1}; F = j{2}; info = j{3};
                if ~F.isDone(), continue; end
                keep(i) = false;
                [ok, out] = F.result();
                switch kind
                    case "asr"
                        if ok
                            obj.Stats.asrSec = obj.Stats.asrSec + F.elapsed();
                            obj.status(sprintf("聞き取りました (%.1f 秒の音声を %.1f 秒で)", info.sec, F.elapsed()));
                            obj.hear(out{1});
                        else
                            obj.status("聞き取れませんでした: " + F.Error.message);
                        end
                    case "reply"
                        obj.Busy = false;
                        if ok
                            text = out{1}; audio = out{2};
                            obj.Stats.replied = obj.Stats.replied + 1;
                            obj.Stats.llmSec = obj.Stats.llmSec + F.elapsed();
                            obj.History(end+1, :) = ["assistant", text];
                            obj.deliver(text, audio, info);
                            n = n + 1;
                        else
                            obj.status("返事を作れませんでした: " + F.Error.message);
                            obj.react("confused", "shrug");
                        end
                end
            end
            obj.Jobs = obj.Jobs(keep);
        end

        function tf = isBusy(obj)
            tf = ~isempty(obj.Jobs);
        end

        function cancel(obj)
            for i = 1:numel(obj.Jobs), obj.Jobs{i}{2}.cancel(); end
            obj.Jobs = {}; obj.Busy = false;
        end

        function delete(obj)
            obj.cancel();
        end
    end

    methods (Access = private)
        function tf = calledByName(obj, text)
            % 名前で呼ばれたか。音声認識は表記がゆれる (エムシップ → エム シップ) ので、
            % 正式名・愛称 (character.json の nicknames) の 2〜3 文字の一致でも当てる
            tf = contains(text, ["ねえ", "ちょっと聞いて", "教えて"]);
            if tf, return; end
            t = slc.normText(text);
            for nm = [obj.CharName, obj.Nicknames]
                n = slc.normText(nm);
                if strlength(n) == 0, continue; end
                for len = max(2, min(3, strlength(n))):strlength(n)
                    for i = 1:strlength(n) - len + 1
                        if contains(t, extractBetween(n, i, i + len - 1)), tf = true; return; end
                    end
                end
            end
        end

        function m = pickModel(obj)
            m = "";
            if isfield(obj.Cfg, "companionModel") && strlength(obj.Cfg.companionModel) > 0, m = obj.Cfg.companionModel;
            elseif isfield(obj.Cfg, "llmModel") && strlength(obj.Cfg.llmModel) > 0, m = obj.Cfg.llmModel;
            end
            names = asl.ollamaModels(obj.Cfg.ollamaUrl);
            if isempty(names), m = ""; return; end
            if strlength(m) > 0 && ~any(names == m | startsWith(names, m + ":")), m = ""; end
            if strlength(m) == 0
                % 小さいモデル (速い) を優先
                sz = regexp(cellstr(names), '(\d+(?:\.\d+)?)b', 'tokens', 'once');   % cellstr: モデルが 1 つでも sz{i}{1} の形にする
                v = inf(numel(names), 1);
                for i = 1:numel(names), if ~isempty(sz{i}), v(i) = str2double(sz{i}{1}); end, end
                [~, i] = min(v); m = names(i);
            end
        end

        function p = buildPrompt(obj, text)
            lines = strings(0, 1);
            if ~isempty(obj.Timeline)
                try
                    sl = obj.Timeline.slides(min(obj.Slide, numel(obj.Timeline.slides)));
                    if iscell(sl), sl = sl{1}; end
                    lines(end+1) = sprintf("スライド %d / %d", obj.Slide, numel(obj.Timeline.slides));
                    if isfield(sl, "slideText")
                        if strlength(string(sl.slideText.title)) > 0, lines(end+1) = "題: " + string(sl.slideText.title); end
                        b = string(sl.slideText.body);
                        if ~isempty(b), lines(end+1) = "本文: " + strjoin(b(:)', " / "); end
                    end
                    if isfield(sl, "text") && strlength(string(sl.text.ja)) > 0, lines(end+1) = "セリフ: " + string(sl.text.ja); end
                catch
                end
            end
            if ~isempty(obj.Heard), lines(end+1) = "発表者の直前の発言: " + strjoin(obj.Heard(max(1, end-2):end), " "); end
            for i = max(1, size(obj.History, 1) - 3):size(obj.History, 1)
                who = "発表者"; if obj.History(i, 1) == "assistant", who = obj.CharName; end
                lines(end+1) = who + ": " + obj.History(i, 2); %#ok<AGROW>
            end
            lines(end+1) = "発表者: " + text;
            lines(end+1) = obj.CharName + ":";
            p = strjoin(lines, newline);
        end

        function deliver(obj, text, audio, info)
            d = struct(text=text, mode="bubble", dur=max(2.5, 0.12 * strlength(text) + 1));
            if ~isempty(audio) && isfield(audio, "y") && ~isempty(audio.y) && ~isempty(obj.Presenter) && isvalid(obj.Presenter) && obj.Presenter.isOpen()
                obj.LiveCount = obj.LiveCount + 1;
                dir = fullfile(obj.Presenter.Dir, "media", "char");
                if ~isfolder(dir), mkdir(dir); end
                name = sprintf("live_%03d.wav", obj.LiveCount);
                audiowrite(fullfile(dir, name), audio.y, audio.fs, BitsPerSample=16);
                d.audio = "media/char/" + name;
                d.env = asl.envelope(audio.y, audio.fs);
                d.dur = numel(audio.y) / audio.fs;
                d.mode = "both";
                obj.Stats.ttsSec = obj.Stats.ttsSec + audio.sec;
            end
            if ~isempty(obj.Presenter) && isvalid(obj.Presenter) && obj.Presenter.isOpen()
                expr = "happy"; act = "";
                if isstruct(info) && isfield(info, "expr") && strlength(info.expr) > 0, expr = info.expr; end
                if isstruct(info) && isfield(info, "act") && strlength(info.act) > 0, act = info.act; end
                a = {struct(type="release"), struct(type="setExpression", expr=expr)};
                if strlength(act) > 0, a{end+1} = struct(type="gesture", name=act); end
                obj.Presenter.act(a);
                obj.Presenter.say(d);
            end
            obj.status(sprintf("返事 (%d 字)", strlength(text)));
            if ~isempty(obj.OnReply), obj.OnReply(text, info); end
        end

        function react(obj, expr, act)
            if isempty(obj.Presenter) || ~isvalid(obj.Presenter) || ~obj.Presenter.isOpen(), return; end
            a = {};
            if strlength(expr) > 0, a{end+1} = struct(type="setExpression", expr=expr); end
            if strlength(act) > 0, a{end+1} = struct(type="gesture", name=act); end
            obj.Presenter.act(a);
        end

        function status(obj, msg)
            if ~isempty(obj.OnStatus), obj.OnStatus(msg); end
        end
    end

    methods (Static)
        function [text, audio] = quickWorker(text, voice, withVoice)
            % 背景スレッド: 決まった言葉を (できれば) 声にする (LLM は使わない)
            audio = struct(y=[], fs=voice.sampleRate, sec=0);
            if withVoice && strlength(text) > 0
                t0 = tic;
                try
                    [y, ~] = slc.synthesize(text, voice, voice.rate);
                    audio.y = y; audio.sec = toc(t0);
                catch
                end
            end
        end

        function [text, audio] = replyWorker(sys, prompt, model, url, voice, withVoice, maxChars)
            % 背景スレッド: Ollama に聞き、整え、(できれば) 声にする
            audio = struct(y=[], fs=voice.sampleRate, sec=0);
            if exist("ollamaChat", "file") == 2
                chat = ollamaChat(model, sys, Endpoint=regexprep(url, '^https?://', ''));
                raw = string(generate(chat, prompt));
            else
                body = struct(model=model, stream=false, messages={{struct(role="system", content=sys), struct(role="user", content=prompt)}}, ...
                    options=struct(temperature=0.5, num_predict=120), keep_alive="30m");
                r = webwrite(url + "/api/chat", body, weboptions(MediaType="application/json", Timeout=120));
                raw = string(r.message.content);
            end
            text = asl.cleanReply(raw, maxChars);
            if withVoice && strlength(text) > 0
                t0 = tic;
                try
                    [y, ~] = slc.synthesize(text, voice, voice.rate);
                    audio.y = y; audio.sec = toc(t0);
                catch
                    audio.y = [];
                end
            end
        end

        function [text, T] = asrWorker(y, fs, cfg, work, lang)
            [text, T] = asl.transcribeWav(y, fs, cfg, work, lang);
        end
    end
end
