classdef EventLog < handle
    % EVENTLOG  発表中のイベント (枚・段階・クリック・動作) を JSONL に残す
    %
    %   L = asl.EventLog(file)          % file が "" なら書かない (メモリだけ)
    %   L.add("slide", struct(k=3))     % 1 行: {"t": 12.345, "ev": "slide", "k": 3}
    %   E = L.events()                  % 構造体配列
    %
    %   文字起こしの本文は書かない (件数・秒数だけ)。時刻は open からの秒。

    properties (SetAccess = private)
        File string = ""
        T0
        Rows = {}
    end

    methods
        function obj = EventLog(file)
            arguments
                file string = ""
            end
            obj.File = file;
            obj.T0 = tic;
            if strlength(file) > 0
                d = fileparts(file);
                if strlength(d) > 0 && ~isfolder(d), mkdir(d); end
                fid = fopen(file, "w", "n", "UTF-8");          % 空にして始める
                if fid > 0, fclose(fid); end
            end
        end

        function add(obj, ev, data)
            arguments
                obj
                ev string
                data struct = struct()
            end
            r = struct(t=round(toc(obj.T0), 3), ev=ev);
            for f = string(fieldnames(data))'
                r.(f) = data.(f);
            end
            obj.Rows{end+1} = r;
            if strlength(obj.File) > 0
                fid = fopen(obj.File, "a", "n", "UTF-8");
                if fid > 0
                    fprintf(fid, "%s\n", jsonencode(r));
                    fclose(fid);
                end
            end
        end

        function E = events(obj)
            E = obj.Rows;
        end

        function s = elapsed(obj)
            s = toc(obj.T0);
        end
    end
end
