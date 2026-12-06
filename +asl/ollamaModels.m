function [names, ok] = ollamaModels(url)
% OLLAMAMODELS  起動している Ollama のモデルの一覧 (localhost だけ)
%
%   [names, ok] = asl.ollamaModels()
%   [names, ok] = asl.ollamaModels("http://localhost:11434")

arguments
    url string = "http://localhost:11434"
end
names = strings(0, 1); ok = false;
h = string(regexp(url, '^https?://([^:/]+)', 'tokens', 'once'));
if isempty(h) || ~ismember(lower(h), ["localhost", "127.0.0.1", "::1"])
    return                                          % PC の外には問い合わせない
end
try
    r = webread(url + "/api/tags", weboptions(Timeout=3));
    if isfield(r, "models") && ~isempty(r.models)
        if iscell(r.models), names = string(cellfun(@(m) m.name, r.models, UniformOutput=false));
        else, names = string({r.models.name})'; end
    end
    ok = true;
catch
end
names = names(:);
end
