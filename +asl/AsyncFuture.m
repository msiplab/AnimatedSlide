classdef AsyncFuture < handle
    % ASYNCFUTURE  背景スレッド (parfeval(backgroundPool)) で関数を動かし、終わったかを待たずに調べる薄い包み
    %
    %   F = asl.AsyncFuture(@(x) x * 2, 1, 21);     % 関数、出力の数、引数…
    %   if F.isDone(), [ok, out] = F.result(); end    % out はセル配列。ok=false なら F.Error
    %   F.cancel()
    %
    %   R2026b で ollamaChat の generate・webread/webwrite・system が背景スレッドで動くことを確かめた
    %   (asl のエージェント・相棒はこれで LLM・whisper-cli・外部コマンドの音声合成を呼ぶ)。
    %   スレッドで動かない関数 (UI・audiorecorder など) は渡さない。

    properties (SetAccess = private)
        Future
        Name string = ""
        T0
        Error = []
    end

    methods
        function obj = AsyncFuture(fcn, nout, varargin)
            obj.T0 = tic;
            obj.Future = parfeval(backgroundPool, fcn, nout, varargin{:});
        end

        function tf = isDone(obj)
            tf = isempty(obj.Future) || ismember(obj.Future.State, ["finished", "failed"]) || ~isempty(obj.Future.Error);
        end

        function tf = isRunning(obj)
            tf = ~obj.isDone();
        end

        function [ok, out] = result(obj)
            % 終わっていなければ待つ。ok=false のとき out は空で Error に理由
            out = {};
            ok = false;
            if isempty(obj.Future), return; end
            try
                wait(obj.Future);
                if ~isempty(obj.Future.Error), obj.Error = obj.Future.Error; return; end
                n = obj.Future.NumOutputArguments;
                if n == 0, out = {}; else, [out{1:n}] = fetchOutputs(obj.Future); end
                ok = true;
            catch e
                obj.Error = e;
            end
        end

        function cancel(obj)
            if ~isempty(obj.Future), try, cancel(obj.Future); catch, end, end
        end

        function s = elapsed(obj)
            s = toc(obj.T0);
        end

        function delete(obj)
            obj.cancel();
        end
    end
end
