function [pubFile, privFile] = certKeys(folder, name, opts)
% CERTKEYS  修了証の鍵の組 (講師用) を作って保存する
%
%   [pubFile, privFile] = asl.certKeys(folder, "dsp2026")
%   [pubFile, privFile] = asl.certKeys(folder, "dsp2026", Passphrase="合言葉")
%   <name>-<kid>_public.json  … 設定の［修了証の公開鍵］(certKeyFile) に入れて資料に含める
%   <name>-<kid>_private.json … 講師だけが持つ (資料・共有フォルダ・git に入れない。Linux・macOS では 600)。合言葉があれば包んで保存
%   鍵は ECDH P-256 (plugins/course/cert.js)。ブラウザだけでも plugins/course/tool.html で同じものを作れる。

arguments
    folder (1,1) string
    name (1,1) string = "course"
    opts.Passphrase (1,1) string = ""
end
if ~isfolder(folder), mkdir(folder); end
k = asl.certRun("makeKeys", struct(pass=opts.Passphrase));
base = fullfile(folder, regexprep(name, "[^\w.-]", "_") + "-" + string(k.pub.kid));
pubFile = base + "_public.json";
privFile = base + "_private.json";
if isfile(privFile), error("asl:certKeys", "%s", sprintf(asl.tr("同じ名前の秘密鍵があります (上書きしません): %s"), privFile)); end
write(pubFile, jsonencode(k.pub, PrettyPrint=true));
write(privFile, jsonencode(k.priv, PrettyPrint=true));
if ~ispc, system(sprintf('chmod 600 "%s"', privFile)); end
end

function write(f, txt)
fid = fopen(f, "w", "n", "UTF-8");
fwrite(fid, unicode2native(char(txt), "UTF-8"));
fclose(fid);
end
