% BatchProcessor.m  — 必须单独存放，不能内嵌于其他函数文件
% FIX: MATLAB 不允许 classdef 块写在函数文件内部；拆出为独立文件

classdef BatchProcessor < handle
    properties
        inputFolder
        outputFolder
        fileList
        results
        logger
        config
        progressCallback
        isRunning
        startTime
    end

    methods

        function obj = BatchProcessor(logger, config)
            obj.logger   = logger;
            obj.config   = config;
            obj.results  = {};
            obj.isRunning = false;
            obj.progressCallback = [];
        end

        function setInputFolder(obj, folder)
            if ~exist(folder, 'dir')
                error('输入文件夹不存在: %s', folder);
            end
            obj.inputFolder = folder;
            obj.fileList    = obj.getImageFiles(folder);
            obj.logger.info('批量处理初始化', sprintf('找到%d个图像文件', length(obj.fileList)));
        end

        function setOutputFolder(obj, folder)
            if ~exist(folder, 'dir')
                mkdir(folder);
            end
            obj.outputFolder = folder;
        end

        function files = getImageFiles(~, folder)
            extensions = {'*.tif','*.tiff','*.png','*.jpg','*.jpeg','*.bmp'};
            files = {};
            for i = 1:length(extensions)
                newFiles = dir(fullfile(folder, extensions{i}));
                for j = 1:length(newFiles)
                    files{end+1} = fullfile(folder, newFiles(j).name); %#ok<AGROW>
                end
            end
        end

        function start(obj)
            if isempty(obj.fileList)
                obj.logger.logWarning('批量处理', '没有找到可处理的图像文件');
                return;
            end
            obj.isRunning = true;
            obj.startTime = tic;
            obj.results   = cell(length(obj.fileList), 1);
            obj.logger.info('批量处理开始', sprintf('处理%d个文件', length(obj.fileList)));

            for i = 1:length(obj.fileList)
                if ~obj.isRunning, break; end
                try
                    obj.processSingleFile(i);
                catch ME
                    obj.logger.logError('批量处理失败', ...
                        sprintf('文件%d/%d: %s', i, length(obj.fileList), ME.message));
                    obj.results{i} = struct('success', false, 'error', ME.message);
                end
                % FIX: 安全地触发进度回调
                if ~isempty(obj.progressCallback)
                    try
                        obj.progressCallback(i/length(obj.fileList), ...
                            sprintf('处理中: %d/%d', i, length(obj.fileList)));
                    catch
                    end
                end
            end

            elapsed = toc(obj.startTime);
            obj.logger.info('批量处理完成', ...
                sprintf('处理%d个文件，耗时%.2f秒', length(obj.fileList), elapsed));
            obj.isRunning = false;
        end

        function processSingleFile(obj, index)
            filePath = obj.fileList{index};
            [~, fileName, ext] = fileparts(filePath);
            obj.logger.debug('处理文件', sprintf('%d/%d: %s', index, length(obj.fileList), fileName));

            img = imread(filePath);
            if size(img, 3) > 1, img = rgb2gray(img); end
            img = logical(img > 0);

            [height, width] = size(img);

            % FIX: 使用 defaultBlocksH/W（已在 ConfigManager.getDefaultConfig 中添加）
            nH          = obj.config.analysis.defaultBlocksH;
            nW          = obj.config.analysis.defaultBlocksW;
            blockLength = ceil(height / nH);
            blockWidth  = ceil(width  / nW);

            densityMatrix = calculateDensityStatic(img, blockLength, blockWidth);

            result           = struct();
            result.fileName  = [fileName, ext];
            result.filePath  = filePath;
            result.imageSize = [height, width];
            result.densityMatrix = densityMatrix;
            result.stats     = calculateStatisticsStatic(densityMatrix);
            result.timestamp = char(datetime('now','Format','yyyy-MM-dd HH:mm:ss'));

            obj.results{index} = result;

            if obj.config.batch.saveIndividual && ~isempty(obj.outputFolder)
                savePath = fullfile(obj.outputFolder, [fileName '_result.mat']);
                save(savePath, 'result');
            end

            obj.logger.debug('文件处理完成', sprintf('%s - 密度均值: %.3f', fileName, result.stats.mean));
        end

        function stop(obj)
            obj.isRunning = false;
            obj.logger.info('批量处理被用户中断');
        end

        function summary = getSummary(obj)
            successful   = 0;
            failed       = 0;
            totalDensity = 0;
            for i = 1:length(obj.results)
                if ~isempty(obj.results{i})
                    r = obj.results{i};
                    if isstruct(r) && isfield(r,'success') && ~r.success
                        failed = failed + 1;
                    else
                        successful = successful + 1;
                        if isfield(r,'stats'), totalDensity = totalDensity + r.stats.mean; end
                    end
                end
            end
            summary.totalFiles  = length(obj.fileList);
            summary.successful  = successful;
            summary.failed      = failed;
            summary.avgDensity  = 0;
            if successful > 0
                summary.avgDensity = totalDensity / successful;
            end
            summary.elapsedTime = toc(obj.startTime);
        end

        function exportReport(obj, reportPath)
            if nargin < 2 || isempty(reportPath)
                reportPath = fullfile(obj.outputFolder, ...
                    sprintf('batch_report_%s.txt', ...
                        char(datetime('now','Format','yyyyMMdd_HHmmss'))));
            end
            summary = obj.getSummary();
            fid     = fopen(reportPath, 'w', 'n', 'UTF-8');
            if fid == -1
                obj.logger.logError('导出报告失败', '无法创建报告文件'); return;
            end
            try
                fprintf(fid, '%s\n批量处理分析报告\n%s\n\n', repmat('=',1,40), repmat('=',1,40));
                fprintf(fid, '生成时间: %s\n', char(datetime('now','Format','yyyy-MM-dd HH:mm:ss')));
                fprintf(fid, '输入文件夹: %s\n输出文件夹: %s\n\n', obj.inputFolder, obj.outputFolder);
                fprintf(fid, '处理统计:\n%s\n', repmat('-',1,40));
                fprintf(fid, '总文件数: %d\n成功处理: %d\n处理失败: %d\n', ...
                    summary.totalFiles, summary.successful, summary.failed);
                fprintf(fid, '平均密度: %.4f\n总耗时: %.2f 秒\n\n', ...
                    summary.avgDensity, summary.elapsedTime);
                fprintf(fid, '详细结果:\n%s\n', repmat('-',1,40));
                for i = 1:length(obj.results)
                    r = obj.results{i};
                    if ~isempty(r) && isstruct(r) && isfield(r,'fileName')
                        fprintf(fid, '%d. %s\n', i, r.fileName);
                        if isfield(r,'stats')
                            fprintf(fid, '   尺寸: %dx%d, 密度均值: %.4f\n', ...
                                r.imageSize(1), r.imageSize(2), r.stats.mean);
                        end
                    end
                end
                fclose(fid);
                obj.logger.info('报告导出成功', reportPath);
            catch ME
                fclose(fid);
                obj.logger.logError('报告导出失败', ME.message);
            end
        end

    end
end

% =========================================================================
% 静态辅助函数（供 BatchProcessor 内部使用，无需 GUI app 引用）
% =========================================================================
function densityMatrix = calculateDensityStatic(img, blockLength, blockWidth)
% 与主文件中的 calculateDensity 保持一致（含 FIX）
if isempty(img) || blockLength <= 0 || blockWidth <= 0
    densityMatrix = []; return;
end
[height, width] = size(img);
nH = ceil(height / blockLength);
nW = ceil(width  / blockWidth);
if nH == 0 || nW == 0, densityMatrix = []; return; end
padH   = nH * blockLength - height;
padW   = nW * blockWidth  - width;
imgPad = padarray(double(img), [padH, padW], 0, 'post');
% FIX: 正确 reshape + permute
blocked = reshape(imgPad, blockLength, nH, blockWidth, nW);
blocked = permute(blocked, [1 3 2 4]);
densityMatrix = squeeze(mean(mean(blocked, 1), 2));
end

function stats = calculateStatisticsStatic(densityMatrix)
stats = struct('mean',0,'std',0,'min',0,'max',0,'entropy',0,'skewness',0,'kurtosis',0);
if isempty(densityMatrix), return; end
vals = densityMatrix(:);
stats.mean     = mean(vals);
stats.std      = std(vals);
stats.min      = min(vals);
stats.max      = max(vals);
stats.skewness = skewness(vals);
stats.kurtosis = kurtosis(vals);
% 简单熵计算
counts = histcounts(vals, max(10, min(50, numel(vals))));
counts = counts(counts > 0);
prob   = counts / sum(counts);
stats.entropy = -sum(prob .* log2(prob));
end
