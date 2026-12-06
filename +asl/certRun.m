function out = certRun(op, in)
% CERTRUN  修了証の暗号 (plugins/course/cert.js) を見えない uihtml で動かす (MATLAB に Java が無くても、ブラウザと同じ WebCrypto で)
%
%   out = asl.certRun("makeKeys", struct(pass=""))                         … 鍵の組 {pub, priv}
%   out = asl.certRun("open", struct(rowsJson=<行の配列の JSON>, priv=<秘密鍵>, pass=""))  … 表の行からコードを拾って開く {rows} か {error}
%   out = asl.certRun("seal", struct(fields=…, pub=<公開鍵>))               … コードを作る (学生の側と同じ。テスト用)
%   使うのは asl.certKeys と asl.openCertCodes。ページ (bridge.html) はネットワークに何も送らない。

page = fullfile(asl.appRoot(), "plugins", "course", "bridge.html");
fig = uifigure(Visible="off", Name="asl cert");
st = struct(ready=false, done=false, json="", error="");
h = uihtml(fig, HTMLSource=page, HTMLEventReceivedFcn=@onEvent);
% 後始末は自分で (入れ子の関数を渡したコールバックがこの作業領域を残すので、onCleanup では見えない窓が溜まった)
try
    waitFor("ready", 30, "ページを開けません");
    id = string(round(rand * 1e9));
    sendEventToHTMLSource(h, "run", struct(id=id, op=string(op), json=string(jsonencode(in))));
    waitFor("done", 120, "暗号の処理が終わりません");
catch err
    finish(); rethrow(err);
end
finish();
if strlength(st.error) > 0, error("asl:cert", "%s", st.error); end
out = jsondecode(st.json);

    function finish()
        if isvalid(h), h.HTMLEventReceivedFcn = []; end
        if isvalid(fig), delete(fig); end
    end

    function onEvent(~, e)
        switch string(e.HTMLEventName)
            case "ready", st.ready = true;
            case "result"
                d = e.HTMLEventData;
                st.json = string(d.json); st.error = string(d.error); st.done = true;
        end
    end
    function waitFor(flag, sec, msg)
        t0 = tic;
        while ~st.(flag)                % 無名関数は st の写しを持つので、入れ子の関数で読む
            if toc(t0) > sec, error("asl:cert", "%s", asl.tr(msg)); end
            pause(0.05);
        end
    end
end
