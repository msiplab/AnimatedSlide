classdef MicListener < handle
    % MICLISTENER  マイクを聞き、話し終えた切れ端 (無音で区切る) を渡す。入力の大きさも知らせる
    %
    %   L = asl.MicListener(micId, OnChunk=@(y, fs) ..., OnLevel=@(db, speaking) ...)
    %   L.start(); L.stop()
    %
    %   audiorecorder (16 kHz) + timer 0.1 秒。雑音の床 + 12 dB (下限 -45 dBFS) を超えたら「話している」。
    %   PauseSec (0.7 秒) 黙ったか MaxSec (12 秒) たったら、その切れ端を OnChunk に渡す (前 0.2 秒・後 0.3 秒を含む)。
    %   getaudiodata は毎回始めからコピーするので、SwapSec (15 秒) ごとに無音の境で recorder を作り直す。
    %   音声は PC の中だけ (OnChunk の先で asl.transcribeWav → whisper.cpp)。

    properties (SetAccess = private)
        Rec = []
        Timer = []
        Fs double = 16000
        MicId double = -1
        Buf double = zeros(0, 1)        % 今の recorder から読んだ音
        Read double = 0                 % 読み終えたサンプル数
        Speaking logical = false
        SilenceFrames double = 0
        SpeechStart double = 0          % Buf の中での話し始め
        Noise double = -60              % 雑音の床 (dB)
        Running logical = false
        T0
        Chunks double = 0
    end
    properties
        OnChunk = []
        OnLevel = []
        PauseSec double = 0.7
        MaxSec double = 12
        SwapSec double = 15
        MinSec double = 0.6
    end

    methods
        function obj = MicListener(micId, opts)
            arguments
                micId double = -1
                opts.OnChunk = []
                opts.OnLevel = []
                opts.Fs double = 16000
            end
            obj.MicId = micId; obj.OnChunk = opts.OnChunk; obj.OnLevel = opts.OnLevel; obj.Fs = opts.Fs;
        end

        function start(obj)
            if obj.Running, return; end
            obj.newRecorder();
            obj.Timer = timer(Period=0.1, ExecutionMode="fixedSpacing", BusyMode="drop", ...
                TimerFcn=@(~, ~) obj.onTick(), ErrorFcn=@(~, e) warning("asl:mic", "%s", e.Data.message));
            obj.Running = true; obj.T0 = tic;
            start(obj.Timer);
        end

        function stop(obj)
            obj.Running = false;
            if ~isempty(obj.Timer), try, stop(obj.Timer); delete(obj.Timer); catch, end, obj.Timer = []; end
            if ~isempty(obj.Rec), try, stop(obj.Rec); catch, end, obj.Rec = []; end
        end

        function delete(obj)
            obj.stop();
        end

        function feed(obj, y)
            % テスト用: マイクの代わりに音を流し込む (16 kHz)
            obj.process(y(:));
        end
    end

    methods (Access = private)
        function newRecorder(obj)
            if obj.MicId >= 0, obj.Rec = audiorecorder(obj.Fs, 16, 1, obj.MicId);
            else, obj.Rec = audiorecorder(obj.Fs, 16, 1); end
            obj.Buf = zeros(0, 1); obj.Read = 0; obj.SpeechStart = 0;
            obj.Judged = 0; obj.SilenceFrames = 0;       % 判定の位置も戻す (戻さないと、作り直した後の 15 秒は判定が止まり、その後すぐまた作り直す)
            record(obj.Rec);
        end

        function onTick(obj)
            % timer の中でエラーになると timer が止まったまま (画面は「聞いている」のまま) になるので、ここで受け止めて知らせる
            try
                obj.tickBody();
            catch err
                warning("asl:mic", "マイクの処理でエラー: %s", err.message);
            end
        end

        function tickBody(obj)
            if ~obj.Running || isempty(obj.Rec), return; end
            n = obj.Rec.TotalSamples;
            if n <= obj.Read, return; end
            y = getaudiodata(obj.Rec);
            new = y(obj.Read+1:end); obj.Read = numel(y);
            obj.process(new);
            % 長くなった recorder は、黙っている間に作り直す
            if ~obj.Speaking && numel(obj.Buf) > obj.SwapSec * obj.Fs
                stop(obj.Rec); obj.newRecorder();
            end
        end

        function process(obj, new)
            obj.Buf = [obj.Buf; new];
            frame = round(0.1 * obj.Fs);
            % 0.1 秒ごとに判定
            while numel(obj.Buf) - obj.lastJudged() >= frame
                i0 = obj.lastJudged() + 1; seg = obj.Buf(i0:i0 + frame - 1);
                obj.Judged = i0 + frame - 1;
                db = 20 * log10(max(rms(seg), 1e-6));
                if ~obj.Speaking, obj.Noise = 0.95 * obj.Noise + 0.05 * db; end
                thr = max(obj.Noise + 12, -45);
                sp = db > thr;
                if ~isempty(obj.OnLevel), obj.OnLevel(db, sp); end
                if sp
                    if ~obj.Speaking
                        obj.Speaking = true; obj.SpeechStart = max(1, i0 - round(0.2 * obj.Fs));
                    end
                    obj.SilenceFrames = 0;
                    if (obj.Judged - obj.SpeechStart) / obj.Fs > obj.MaxSec, obj.emit(obj.Judged); end
                elseif obj.Speaking
                    obj.SilenceFrames = obj.SilenceFrames + 1;
                    if obj.SilenceFrames * 0.1 >= obj.PauseSec
                        obj.emit(min(numel(obj.Buf), obj.Judged + round(0.3 * obj.Fs)));
                    end
                end
            end
        end

        function j = lastJudged(obj)
            if isempty(obj.Judged), obj.Judged = 0; end
            j = obj.Judged;
        end

        function emit(obj, iEnd)
            y = obj.Buf(obj.SpeechStart:iEnd);
            obj.Speaking = false; obj.SilenceFrames = 0; obj.SpeechStart = 0;
            if numel(y) / obj.Fs >= obj.MinSec
                obj.Chunks = obj.Chunks + 1;
                if ~isempty(obj.OnChunk), obj.OnChunk(y, obj.Fs); end
            end
        end
    end

    properties (Access = private)
        Judged = 0
    end
end
