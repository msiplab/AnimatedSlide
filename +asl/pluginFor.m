function obj = pluginFor(kind)
% PLUGINFOR  @ 行の語 (chart など) かプラグインの id を受け持つプラグインを作って返す (factory)。無ければ []
%
%   obj = asl.pluginFor("chart")      % asl.Plugin を継いだもの (plugin.json の matlab のクラス。無ければ asl.Plugin)
%   obj = asl.pluginFor("scene")      % id でも引く (id を先に、次に @ 行の語)
%   asl.pluginFor()                   % 作ったものを捨てる (取り込んだ・直した・許可を変えたプラグインを読み直すとき。asl.plugins(Refresh=true) と一緒に)
%
%   同じプラグインは 1 つだけ作って使い回す (MATLAB を通して)。クラスは plugins/<id>/ にあるので、そのフォルダをパスに足す。
%   利用者の MATLAB のコードのプラグイン (type = "matlab") は、**許可 (asl.pluginApproval) を確かめてから**フォルダをパスに足し、
%   使い回すときも毎回確かめる (許可が消えたら捨てる)。許可されていないフォルダは決してパスに乗せない。
%   クラスの名前が組み込みのプラグインのクラスやほかの関数と同じなら使わない (組み込みを乗っ取らせない)。

persistent made
if isempty(made) || nargin == 0, made = dictionary(string.empty, {}); end
obj = [];
if nargin == 0, return; end
kind = string(kind);
P = asl.plugins();
i = find([P.id] == kind, 1);
if isempty(i), i = find(arrayfun(@(p) any(p.directives == kind), P), 1); end
if isempty(i), return; end
p = P(i);
userCode = ~p.builtin && p.type == "matlab";
if userCode && isdeployed                             % 単独アプリ (MATLAB Compiler) は後から足した MATLAB のコードを動かせない
    warning("asl:livePlugin", "単独アプリでは MATLAB のコードのプラグインは使えません (MATLAB で AnimatedSlide を使ってください): %s", p.id);
    return
end
if userCode && ~asl.pluginApproval(p.id)            % 許可されていない: パスにも乗せず、作ってあったものも捨てる
    if isKey(made, p.id), made(p.id) = []; end
    rmFromPath(p.dir);
    return
end
onPath = strlength(p.matlab) == 0 || isdeployed || any(strcmp(strsplit(path, pathsep), char(p.dir)));
if ~onPath
    if userCode
        bad = shadowed(p.dir);
        if ~isempty(bad)
            warning("asl:livePlugin", "プラグイン %s のフォルダに、MATLAB・AnimatedSlide・SlideCore の関数と同じ名前のファイルがあるので使いません: %s", p.id, strjoin(bad, ", "));
            return
        end
    end
    addpath(p.dir);                                   % パスが戻された (テストの PathFixture など) ときも足し直し、作り直す
end
if isKey(made, p.id) && onPath
    c = made(p.id); obj = c{1};
    if isvalid(obj), return; end
end
if p.type == "preset"
    obj = asl.PresetPlugin(p.manifest, p.dir);           % 宣言だけ (利用者のプラグイン)
elseif userCode
    obj = feval(p.matlab, p.manifest, p.dir);
    if ~isa(obj, "asl.LivePlugin")
        warning("asl:livePlugin", "プラグイン %s のクラス %s は asl.LivePlugin を継いでいないので使いません", p.id, p.matlab);
        obj = []; return
    end
elseif strlength(p.matlab) > 0
    obj = feval(p.matlab, p.manifest, p.dir);
else
    obj = asl.Plugin(p.manifest, p.dir);
end
made(p.id) = {obj};
end

function bad = shadowed(d)
% プラグインのフォルダの .m / .p / .mlx が、MATLAB 本体・AnimatedSlide・SlideCore の関数やクラスと同じ名前なら、その名前 (組み込みを乗っ取らせない)
bad = strings(1, 0);
roots = [string(matlabroot), string(fileparts(fileparts(mfilename("fullpath"))))];
w = which("slc.version"); if ~isempty(w), roots(end+1) = string(fileparts(fileparts(w))); end
f = [dir(fullfile(d, "**", "*.m")); dir(fullfile(d, "**", "*.p")); dir(fullfile(d, "**", "*.mlx"))];
for i = 1:numel(f)
    [~, name] = fileparts(f(i).name);
    hits = string(which(name, "-all"));
    hits = hits(strlength(hits) > 0 & ~startsWith(hits, string(d)));
    if any(startsWith(hits, roots)) || any(hits == "built-in" | startsWith(hits, "built-in")), bad(end+1) = name; end %#ok<AGROW>
end
bad = unique(bad);
end

function rmFromPath(d)
if any(strcmp(strsplit(path, pathsep), char(d))), rmpath(d); end
end
