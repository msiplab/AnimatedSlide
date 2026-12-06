function id = roleChar(cfg)
% ROLECHAR  性格・名前に使うキャラクター: サブ (アシスタント) の姿、無ければメインの姿、それも無ければ "" (0.24.0)
%
%   id = asl.roleChar(cfg)      % 相棒 (chat)・学生の質問の口調 (asl.Companion・asl.studentQuestions)

id = string(asl.getf(cfg, "buddyChar", ""));
if strlength(id) == 0, id = string(asl.getf(cfg, "mainChar", "")); end
if ismember(id, ["(なし)", "(none)"]), id = ""; end
end
