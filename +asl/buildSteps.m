function [steps, msgs] = buildSteps(S, P, T)
% BUILDSTEPS  スライドごとの「段階」(Space で送る単位) を決める
%
%   steps = asl.buildSteps(S, P, T)
%
%   S : セリフ table、P : asl.pointerOnly のポインタ (スライドごとのセル)、T : asl.readDirectives の @ 行
%   steps(k) : 構造体
%     nSteps  … 段階の数 (段階 0 = スライドを出した直後。段階 i で i 番目の印のポインタが出る)
%     pointer … セル。各要素は struct(step, x, y, kind, label, box)。kind "hide" はポインタを消す
%     cues    … セル。@cue の struct(step, args)。mark:N は段階 N、step:N は段階 N (N が印の数を超えれば段階を足す)
%     enter   … セル。@expr / @say など、スライドを出したときの指示 (struct(kind, pos, args))
%     fx      … プラグインの @ 行 (@chart など。asl.pluginFor)。fx.<プラグインの id> = struct(kind, items)、
%                items はセル (プラグインの build の結果、書いた順)。データと要る段階は asl.exportViewer がプラグインの export で決める
%   段階は 印の数、@cue の最大の段階、プラグインの段階 (グラフなら from + nBuild - 1) のうち最大。
%   宣言だけのプラグイン (asl.PresetPlugin。@theme title など) は、ここでひな形の @ 行に展開してから同じように扱う (3 段まで)。
%   msgs: 展開できなかったひな形などの知らせ

n = height(S);
msgs = strings(0, 1);
steps = repmat(struct(nSteps=0, pointer={{}}, cues={{}}, enter={{}}, fx=struct()), n, 1);
for k = 1:n
    ev = [];
    if k <= numel(P), ev = P{k}; end
    pts = cell(numel(ev), 1);
    for i = 1:numel(ev)
        pts{i} = struct(step=i, x=ev(i).x, y=ev(i).y, kind=ev(i).kind, label=ev(i).label, box=ev(i).box);
    end
    nSteps = numel(ev);
    cues = {}; enter = {}; fx = struct();
    if ~isempty(T)
        R = T(T.slide == k, :);
        queue = arrayfun(@(i) struct(kind=R.kind(i), pos={R.pos{i}}, args=R.args{i}, depth=0), (1:height(R))');
        while ~isempty(queue)
            q = queue(1); queue(1) = [];
            kind = q.kind; pos = q.pos; args = q.args;
            if ~ismember(kind, ["cue", "expr", "say", "char", "wait", "hide"])
                try
                    obj = asl.pluginFor(kind);
                catch err
                    msgs(end+1) = sprintf("スライド %d: @%s のプラグインを作れませんでした: %s", k, kind, err.message); continue %#ok<AGROW>
                end
                if isa(obj, "asl.PresetPlugin")             % 宣言だけのプラグイン: ひな形の @ 行に展開して先頭に戻す
                    if q.depth >= 3, msgs(end+1) = sprintf("スライド %d: @%s のひな形が深すぎます (3 段まで)", k, kind); continue; end %#ok<AGROW>
                    [rows, m] = obj.expand(kind, pos, args, k);
                    msgs = [msgs; m(:)]; %#ok<AGROW>
                    add = arrayfun(@(r) struct(kind=r.kind, pos={r.pos}, args=r.args, depth=q.depth + 1), rows);
                    queue = [add(:); queue(:)];
                    continue
                end
            end
            switch kind
                case "cue"
                    st = cueStep(pos);
                    if isnan(st), continue; end
                    cues{end+1} = struct(step=st, args=args); %#ok<AGROW>
                    nSteps = max(nSteps, st);
                case {"expr", "say", "char", "wait", "hide"}
                    enter{end+1} = struct(kind=kind, pos=pos, args=args); %#ok<AGROW>
                otherwise
                    try, obj = asl.pluginFor(kind); catch, obj = []; end   % プラグインの @ 行 (factory。無い語は readDirectives が拾わない)
                    if isempty(obj)
                        Pl = asl.plugins(); pl = Pl(arrayfun(@(x) any(x.directives == kind), Pl));
                        if ~isempty(pl) && pl(1).type == "matlab"
                            msgs(end+1) = sprintf("スライド %d: @%s のプラグイン %s は MATLAB のコードを含みます。許可されていないので使いません (アプリの確認か、「プラグイン」のタブ)", k, kind, pl(1).id); %#ok<AGROW>
                        end
                        continue
                    end
                    id = matlab.lang.makeValidName(obj.Id);     % id に - があっても (live-poll など) フィールド名にできるように
                    if ~isfield(fx, id), fx.(id) = struct(kind=kind, items={{}}); end
                    fx.(id).items{end+1} = obj.build(kind, pos, args, k);
            end
        end
    end
    steps(k).nSteps = nSteps;
    steps(k).pointer = pts;
    steps(k).cues = cues;
    steps(k).enter = enter;
    steps(k).fx = fx;
end
end

function st = cueStep(pos)
% "mark:2" / "step:3" / "start" / "end" → 段階の番号 (start = 0。end は NaN で後回し)
st = NaN;
if isempty(pos), st = 0; return; end
p = lower(pos(1));
if p == "start" || p == "enter", st = 0; return; end
m = regexp(p, '^(mark|step):(\d+)$', 'tokens', 'once');
if ~isempty(m), st = str2double(m(2)); end
end
