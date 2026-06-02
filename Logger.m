% Logger.m  — 必须单独存放，不能内嵌于其他函数文件
% FIX: MATLAB 不允许 classdef 块写在函数文件内部；拆出为独立文件

classdef Logger < handle
    properties
        logFile
        logLevel
        logEntries
        maxEntries
    end

    properties (Constant)
        LEVEL_DEBUG   = 1;
        LEVEL_INFO    = 2;
        LEVEL_WARNING = 3;
        LEVEL_ERROR   = 4;
    end

    methods

        function obj = Logger(logFile)
            % 构造函数
            if nargin < 1 || isempty(logFile)
                obj.logFile = fullfile(tempdir, ...
                    sprintf('density_analysis_%s.log', ...
                        char(datetime('now','Format','yyyyMMdd'))));
            else
                obj.logFile = logFile;
            end
            obj.logLevel   = Logger.LEVEL_DEBUG;
            obj.logEntries = {};
            obj.maxEntries = 10000;

            % FIX: 使用 repmat 生成分隔线，不是 '='*ones(1,80)（产生数值数组）
            obj.writeToFile(repmat('=', 1, 80));
            obj.writeToFile(sprintf('日志系统启动 - %s', ...
                char(datetime('now','Format','yyyy-MM-dd HH:mm:ss'))));
            obj.writeToFile(repmat('=', 1, 80));
        end

        function debug(obj, message, details)
            if nargin < 3, details = ''; end
            if obj.logLevel <= Logger.LEVEL_DEBUG
                obj.log('DEBUG', message, details);
            end
        end

        function info(obj, message, details)
            if nargin < 3, details = ''; end
            if obj.logLevel <= Logger.LEVEL_INFO
                obj.log('INFO', message, details);
            end
        end

        % FIX: 方法名改为 logWarning 避免与 MATLAB 内置 warning() 冲突
        function logWarning(obj, message, details)
            if nargin < 3, details = ''; end
            if obj.logLevel <= Logger.LEVEL_WARNING
                obj.log('WARNING', message, details);
            end
        end

        % FIX: 方法名改为 logError 避免与 MATLAB 内置 error() 冲突
        function logError(obj, message, details)
            if nargin < 3, details = ''; end
            if obj.logLevel <= Logger.LEVEL_ERROR
                obj.log('ERROR', message, details);
            end
        end

        function log(obj, level, message, details)
            % 核心日志记录
            if nargin < 4, details = ''; end
            timestamp = char(datetime('now','Format','yyyy-MM-dd HH:mm:ss'));

            entry           = struct();
            entry.timestamp = timestamp;
            entry.level     = level;
            entry.message   = message;
            entry.details   = details;

            obj.logEntries{end+1} = entry;
            if length(obj.logEntries) > obj.maxEntries
                obj.logEntries(1) = [];
            end

            logStr = sprintf('[%s] %s: %s', timestamp, level, message);
            if ~isempty(details)
                logStr = [logStr ' - ' details];
            end

            % 输出到命令窗口
            switch level
                case {'ERROR','WARNING'}
                    fprintf(2, '%s\n', logStr);
                otherwise
                    fprintf('%s\n', logStr);
            end

            obj.writeToFile(logStr);
        end

        function writeToFile(obj, text)
            try
                fid = fopen(obj.logFile, 'a', 'n', 'UTF-8');
                if fid ~= -1
                    fprintf(fid, '%s\n', text);
                    fclose(fid);
                end
            catch
                % 忽略文件写入错误，避免日志问题干扰主程序
            end
        end

        function entries = getEntries(obj, level, n)
            if nargin < 2 || isempty(level)
                entries = obj.logEntries;
            else
                mask    = cellfun(@(e) strcmp(e.level, level), obj.logEntries);
                entries = obj.logEntries(mask);
            end
            if nargin >= 3 && ~isempty(n) && length(entries) > n
                entries = entries(end-n+1:end);
            end
        end

        function clear(obj)
            obj.logEntries = {};
            obj.writeToFile('日志已清除');
        end

        function exportToFile(obj, filename)
            try
                fid = fopen(filename, 'w', 'n', 'UTF-8');
                if fid ~= -1
                    for i = 1:length(obj.logEntries)
                        e = obj.logEntries{i};
                        fprintf(fid, '[%s] %s: %s\n', e.timestamp, e.level, e.message);
                        if ~isempty(e.details)
                            fprintf(fid, '   详情: %s\n', e.details);
                        end
                    end
                    fclose(fid);
                    obj.info('日志导出成功', sprintf('文件: %s', filename));
                end
            catch ME
                obj.logError('日志导出失败', ME.message);
            end
        end

    end
end
