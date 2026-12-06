function [cast, ids, msgs] = castConfig(cfg)
% CASTCONFIG  舞台に出す 2 人の役 (メイン = プレゼンター、サブ = アシスタント) を設定から決める (asl.roles の薄い包み)
%
%   [cast, ids, msgs] = asl.castConfig(cfg)
%   cast : struct(main, buddy)。それぞれ struct(char, pos, scale, voice) か [] (役なし)。char が "" なら声だけ。
%          timeline の config.cast (ページ plugins/cast/page.js が読む。ナレーションではメインの口が動き、サブは @say・質問・返事)
%   ids  : 姿のあるキャラクターの id。msgs : 注意
%   設定の項目は asl.roles を参照 (0.24.0 で mainChar / mainVoice / buddyChar / buddyVoice / buddyAsks に整理。
%   0.23 までの castMain / castBuddy / portrait / character / narrator は asl.loadProject が読み替える)

r = asl.roles(cfg);
cast = r.cast; ids = r.ids; msgs = r.msgs;
end
