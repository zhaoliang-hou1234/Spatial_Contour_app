% ConfigManager.m  — 必须单独存放，不能内嵌于其他函数文件
% FIX: MATLAB 不允许 classdef 块写在函数文件内部；拆出为独立文件

classdef ConfigManager
    methods (Static)

        function config = loadConfig(configFile)
            % 加载配置文件
            if nargin < 1 || isempty(configFile)
                configFile = 'density_analysis_config.mat';
            end
            if exist(configFile, 'file')
                loaded = load(configFile);
                config = loaded.config;
                % 合并缺失字段
                config = ConfigManager.mergeWithDefaults(config);
            else
                config = ConfigManager.getDefaultConfig();
            end
        end

        function saveConfig(config, configFile)
            % 保存配置文件
            if nargin < 2 || isempty(configFile)
                configFile = 'density_analysis_config.mat';
            end
            save(configFile, 'config');
        end

        function config = getDefaultConfig()
            % 获取默认配置
            % FIX: 补充 BatchProcessor 中需要的 defaultBlocksH / defaultBlocksW 字段
            config = struct();

            config.analysis = struct(...
                'minBlocks',      5,   ...
                'maxBlocksH',   200,   ...
                'maxBlocksW',   100,   ...
                'defaultBlocksH', 78,  ...   % FIX: BatchProcessor 使用此字段
                'defaultBlocksW', 40,  ...   % FIX: BatchProcessor 使用此字段
                'contourLevels',   8,  ...
                'smoothFactor',  0.8,  ...
                'interpMaxPx',   400);

            config.display = struct(...
                'colormap',   'parula',       ...
                'showGrid',    true,          ...
                'gridColor',  [0.5 0.5 0.5], ...
                'contourColor', 'w');

            config.export = struct(...
                'imageFormat',     'png', ...
                'imageResolution',  300,  ...
                'exportData',       true, ...
                'exportReport',     true);

            config.cache = struct(...
                'strategy',     'smart', ...
                'maxCacheSize',   1024,  ...  % MB
                'cacheResults',   true);

            config.batch = struct(...
                'maxConcurrent',    4,   ...
                'timeout',        300,   ...
                'saveIndividual',  true);
        end

        function config = mergeWithDefaults(config)
            % 将已加载配置与默认配置合并，确保所有字段存在
            defaultConfig = ConfigManager.getDefaultConfig();
            config = ConfigManager.mergeStructs(defaultConfig, config);
        end

    end

    methods (Static, Access = private)

        function merged = mergeStructs(default, custom)
            % 递归合并：custom 覆盖 default，但保留 default 中 custom 没有的字段
            merged = default;
            fields = fieldnames(custom);
            for i = 1:length(fields)
                f = fields{i};
                if isfield(default, f) && isstruct(default.(f)) && isstruct(custom.(f))
                    merged.(f) = ConfigManager.mergeStructs(default.(f), custom.(f));
                else
                    merged.(f) = custom.(f);
                end
            end
        end

    end
end
