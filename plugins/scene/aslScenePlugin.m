classdef aslScenePlugin < asl.Plugin
    % ASLSCENEPLUGIN  背景・前景 (@bg / @fg) のプラグイン。ページ側は plugins/scene/page.js
    %
    %   @bg color=#123456                      … スライドの外側 (黒帯・余白) の色
    %   @bg image=room.png fit=cover blur=6 dim=0.3
    %   @bg video=clouds.mp4                   … 動画 (音なし・繰り返し)。WebM (VP9) でなければ書き出しのときに ffmpeg で変換して縮める
    %   @bg image=city.png motion=pan-left dur=20        … カメラワーク (pan-left/right, tilt-up/down, zoom-in/out, drift, none)
    %   @bg image=city.png from="x=0 zoom=1" to="x=-0.1 y=0.05 zoom=1.3 roll=4" dur=30 loop=alternate   (x, y = 舞台の幅・高さの割合、roll = 度)
    %   @bg margin=0.06                        … このスライドを縮めて背景を見せる
    %   @bg none                               … このスライドは背景なし (黒)
    %   @fg image=frame.png at=0,0,1,1         … スライドの上 (キャラクターの下) に画像。at = x,y,w,h (スライドの割合)
    %   @fg text="Q&A" at=0.8,0.1 size=48 color=#fff from=2   … 文字。from = 出す段階
    %   @ 行の無いスライドは、設定タブの「背景・前景」の値 (sceneBg* / sceneMotion* / sceneMargin) を使う。
    %   ファイルは台本 → PDF → tex → 出力先 → pwd のフォルダの順に探し、<viewer>/media/scene/ にコピーする (同じ中身は 1 つ)。

    methods
        function obj = aslScenePlugin(varargin)
            obj@asl.Plugin(varargin{:});
        end

        function item = build(~, kind, pos, args, ~)
            item = args;
            item.kind = string(kind);
            if ~isempty(pos) && any(lower(pos) == "none"), item.none = true; end
        end

        function [items, nSteps, msgs] = export(obj, items, k, cfg, ctx)
            msgs = strings(0, 1);
            nSteps = 0;
            for i = 1:numel(items)
                it = items{i};
                for f = ["image", "video"]
                    if isfield(it, f) && strlength(string(it.(f))) > 0
                        [rel, m] = obj.media(string(it.(f)), f, cfg, ctx);
                        msgs = [msgs; m]; %#ok<AGROW>
                        if strlength(rel) == 0, it = rmfield(it, f); else, it.(f) = rel; end
                    end
                end
                if isfield(it, "from"), nSteps = max(nSteps, str2double(string(it.from))); end
                items{i} = it;
            end
            msgs = "スライド " + k + ": " + msgs;
        end

        function [conf, msgs] = exportConfig(obj, cfg, ctx)
            % 設定の［背景の画像・動画］をコピーし、ページには media/scene/… の相対パスを渡す (この PC のパスを timeline に書かない)
            conf = struct(sceneBgFile="", sceneBgKind="");
            msgs = strings(0, 1);
            if ~isfield(cfg, "sceneBgFile") || strlength(cfg.sceneBgFile) == 0, return; end
            kind = "image"; if isVideo(cfg.sceneBgFile), kind = "video"; end
            [rel, msgs] = obj.media(string(cfg.sceneBgFile), kind, cfg, ctx);
            conf.sceneBgFile = rel; conf.sceneBgKind = kind;
        end

        function cb = layout(~, cb, ~, items, cfg)
            m = 0;
            if isfield(cfg, "sceneMargin"), m = double(cfg.sceneMargin); end
            for i = 1:numel(items)                      % このスライドの @bg margin= が優先
                if items{i}.kind == "bg" && isfield(items{i}, "margin"), m = str2double(string(items{i}.margin)); end
            end
            if ~(m > 0), return; end
            m = min(m, 0.3);
            c = [cb(1) + cb(3) / 2, cb(2) + cb(4) / 2];
            cb = [c(1) - cb(3) * (1 - 2 * m) / 2, c(2) - cb(4) * (1 - 2 * m) / 2, cb(3) * (1 - 2 * m), cb(4) * (1 - 2 * m)];
        end
    end

    methods (Access = private)
        function [rel, msgs] = media(~, name, kind, cfg, ctx)
            % ファイルを探して media/scene/ にコピー (動画は WebM に)。rel = ページから見た相対パス
            rel = ""; msgs = strings(0, 1);
            src = findFile(name, ctx.srcDirs);
            if strlength(src) == 0
                msgs = "背景・前景のファイルが見つかりません: " + name; return
            end
            if ~isfolder(ctx.mediaDir), mkdir(ctx.mediaDir); end
            d = dir(src);
            [~, base, ext] = fileparts(src);
            tag = base + "-" + lower(dec2hex(mod(round(d.datenum * 86400) + d.bytes, 2^32)));
            if kind == "video" || isVideo(src)
                w = 1280; sec = 30;
                if isfield(cfg, "sceneVideoWidth"), w = double(cfg.sceneVideoWidth); end
                if isfield(cfg, "sceneVideoMaxSec"), sec = double(cfg.sceneVideoMaxSec); end
                out = fullfile(ctx.mediaDir, tag + "-" + w + "-" + sec + ".webm");
                if ~isfile(out)
                    ff = "ffmpeg"; if isfield(cfg, "ffmpeg") && strlength(cfg.ffmpeg) > 0, ff = cfg.ffmpeg; end
                    % 発表窓 (uihtml の Chromium) は H.264 の MP4 を再生できない (VP9 / AV1 の WebM はできる) ので、いつも WebM に
                    cmd = sprintf('"%s" -y -v error -i "%s" -t %g -an -vf "scale=''min(%d,iw)'':-2" -c:v libvpx-vp9 -b:v 0 -crf 36 -row-mt 1 -deadline good -cpu-used 4 "%s"', ...
                        ff, src, sec, w, out);
                    [st, o] = system(cmd);
                    if st ~= 0 || ~isfile(out)
                        if isfile(out), delete(out); end
                        msgs = "背景の動画を WebM にできませんでした (ffmpeg): " + name + " " + strtrim(string(o)); return
                    end
                end
            else
                out = fullfile(ctx.mediaDir, tag + lower(ext));
                if ~isfile(out), copyfile(src, out); end
            end
            [~, fn, fe] = fileparts(out);
            rel = "media/" + string(lastFolder(ctx.mediaDir)) + "/" + fn + fe;
        end
    end
end

function tf = isVideo(f)
[~, ~, e] = fileparts(string(f));
tf = ismember(lower(e), [".webm", ".mp4", ".mov", ".m4v", ".mkv", ".avi"]);
end

function p = findFile(name, dirs)
p = "";
if ~isempty(regexp(name, '^([A-Za-z]:[\\/]|[\\/])', "once")) && isfile(name), p = string(name); return; end   % 絶対パス
for d = dirs                                   % 台本 → PDF → tex → 出力先 → pwd の順 (asl.exportViewer の srcDirs)
    c = fullfile(d, name);
    if isfile(c), p = string(c); return; end
end
end

function n = lastFolder(d)
[~, n] = fileparts(d);
end
