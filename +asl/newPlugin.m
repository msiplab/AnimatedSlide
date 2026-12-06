function dir = newPlugin(id, opts)
% NEWPLUGIN  利用者のプラグインのひな形を作る (asl.userPluginsDir の中に)
%
%   asl.newPlugin("mytheme")                       % 宣言だけ (preset): plugin.json に @mytheme のひな形
%   asl.newPlugin("mylive", Type="matlab")         % MATLAB のコード: plugin.json + <id>Plugin.m (asl.LivePlugin)
%   asl.newPlugin("x", Directive="fx")             % 受け持つ @ 行の語 (既定は id)
%   dir = asl.newPlugin(…)                         % 作ったフォルダ
%
%   作ったあと、アプリの「プラグイン」のタブで［読み直す］。作り方の詳しい説明は docs/PLUGINS.md。

arguments
    id string
    opts.Type string {mustBeMember(opts.Type, ["preset", "matlab"])} = "preset"
    opts.Directive string = ""
    opts.Name string = ""
end
if ~isempty(regexp(id, '[^\w\-]', "once")) || strlength(id) == 0
    error("asl:newPlugin", "id は英数字・_・- だけにしてください: %s", id);
end
if strlength(opts.Directive) == 0, opts.Directive = regexprep(id, '[^A-Za-z0-9]', ""); end
if isempty(regexp(opts.Directive, '^[A-Za-z][A-Za-z0-9]*$', "once"))
    error("asl:newPlugin", "@ 行の語は英字で始まる英数字にしてください (Directive=…): %s", opts.Directive);
end
P = asl.plugins();
if any([P.id] == id) || any(ismember([id, opts.Directive], [P.directives, P.id, "char", "expr", "say", "cue", "wait", "hide"]))
    error("asl:newPlugin", "id か @ 行の語が、組み込みのプラグインや本体の語と重なります: %s / @%s", id, opts.Directive);
end
if strlength(opts.Name) == 0, opts.Name = id; end
dir = fullfile(asl.userPluginsDir(), id);
if isfolder(dir), error("asl:newPlugin", "もうあります: %s", dir); end
mkdir(dir);
m = struct(id=id, name=opts.Name, version="1.0.0", type=opts.Type, ...
    description="@" + opts.Directive + " … (ここに説明)", directives={{char(opts.Directive)}});
if opts.Type == "preset"
    m.presets = struct(sample={{'bg color=#10243a margin=0.05', 'fg text="{text}" at=0.5,0.08 size=48'}});
else
    cls = matlab.lang.makeValidName(id) + "Plugin";
    m.matlab = cls;
    writeText(fullfile(dir, cls + ".m"), [
        "classdef " + cls + " < asl.LivePlugin"
        "    % " + upper(cls) + "  MATLAB のコードのプラグイン (@" + opts.Directive + ")。docs/PLUGINS.md を参照"
        ""
        "    methods"
        "        function obj = " + cls + "(varargin)"
        "            obj@asl.LivePlugin(varargin{:});"
        "        end"
        ""
        "        function img = render(~, item, k, cfg) %#ok<INUSD>"
        "            % 書き出すときの絵 (figure / PNG のパス / 画像の配列)。ブラウザ版・PWA ではこれが出る"
        "            img = figure(Visible=""off"", Color=""w"", Position=[100 100 640 480]);"
        "            text(0.5, 0.5, ""@" + opts.Directive + " "" + string(asl.getf(item, ""text"", """")), HorizontalAlignment=""center"", FontSize=24);"
        "            axis off;"
        "        end"
        ""
        "        function onEvent(~, ev, api) %#ok<INUSD>"
        "            % 発表中: ev.name = start / slide / step / answer / click / end。api.show / clear / say / act / goto"
        "        end"
        "    end"
        "end"]);
end
writeText(fullfile(dir, "plugin.json"), string(jsonencode(m, PrettyPrint=true)));
writeText(fullfile(dir, "README.md"), ["# " + opts.Name; ""; "台本: `@" + opts.Directive + " sample text=""…""`"; ""; "作り方: AnimatedSlide の docs/PLUGINS.md"]);
fprintf("プラグインのひな形を作りました: %s\n  アプリの「プラグイン」のタブで［読み直す］を押してください。\n", dir);
end

function writeText(file, lines)
fid = fopen(file, "w", "n", "UTF-8");
fprintf(fid, "%s", strjoin(lines, newline));
fclose(fid);
end
