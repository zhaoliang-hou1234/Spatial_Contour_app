function contourtry()
% contourtry - 密度分布分析与可视化系统

% --- 常量定义 ---
DEFAULT_HEIGHT_BLOCKS  = 78;
DEFAULT_WIDTH_BLOCKS   = 40;
DEFAULT_CONTOUR_LEVELS = 8;
INTERP_MAX_PX          = 400;

VERSION    = '2.1.0';
BUILD_DATE = '2025-03-05';

% 创建主窗口
fig = figure('Name', sprintf('密度分布分析与可视化系统 v%s', VERSION), ...
    'Position', [100 100 1400 900], ...
    'NumberTitle', 'off', ...
    'MenuBar', 'none', ...
    'ToolBar', 'figure');

% 初始化应用结构体
app = struct();
app.imageLoaded       = false;
app.originalImage     = [];
app.densityMatrix     = [];
app.blockSize         = [20, 20];
app.bestBlockSize     = [20, 20];
app.detailBlockSize   = [20, 20];
app.densityChangeBlockSize = [20, 20];
app.analysisImageHash = -1;
app.lastNH            = -1;
app.lastNW            = -1;
app.isRunning         = false;
app.fig               = fig;
app.version           = VERSION;
app.buildDate         = BUILD_DATE;
app.ui                = struct();   % 预初始化，避免后续字段丢失

% 初始化日志系统  （Logger 现在是独立文件 Logger.m）
app.logger = Logger();
app.logger.info('系统启动', sprintf('版本 %s 构建于 %s', VERSION, BUILD_DATE));

% 加载配置文件  （ConfigManager 现在是独立文件 ConfigManager.m）
try
    app.config = ConfigManager.loadConfig();
    app.logger.info('配置文件加载成功');
catch ME
    app.config = ConfigManager.getDefaultConfig();
    app.logger.logWarning('使用默认配置', ME.message);
end

% ---- FIX: createGUI 返回更新后的 app（含 ui 句柄）----
app = createGUI(app);

% 存储应用数据
set(fig, 'UserData', app);

% 创建菜单栏（需要 fig 已存在）
createMenuBar(app);

% 自动加载测试图像（路径仅供开发测试，文件不存在时跳过）
testImagePath = '';   % 留空则跳过；填入本机路径可快速测试
if ~isempty(testImagePath) && exist(testImagePath, 'file')
    loadImageFromPath(fig, testImagePath);
    runAnalysisNow([], [], fig);
    app = get(fig, 'UserData');
    app.logger.info('测试图像加载完成');
    set(fig, 'UserData', app);
end
end

% =========================================================================
%  GUI 创建函数  — FIX: 返回 app 以保留 ui 句柄
% =========================================================================
function app = createGUI(app)
fig = app.fig;

% 主面板
mainPanel = uipanel('Parent', fig, 'Position', [0.02 0.02 0.96 0.96], ...
    'Title', sprintf('控制面板 - 版本 %s', app.version), ...
    'FontSize', 12, 'FontWeight', 'bold');

% 左侧控制面板
leftPanel = uipanel('Parent', mainPanel, 'Position', [0.02 0.05 0.25 0.90], ...
    'Title', '参数设置', 'FontSize', 11);

% 右侧显示面板
rightPanel = uipanel('Parent', mainPanel, 'Position', [0.29 0.05 0.70 0.90], ...
    'Title', '结果显示', 'FontSize', 11);

% FIX: 两个子函数都返回 app
app = createDisplayAxes(app, rightPanel);
app = createControlWidgets(app, leftPanel);
end

% -------------------------------------------------------------------------
function app = createDisplayAxes(app, parent)
app.ui.origAxes = axes('Parent', parent, 'Position', [0.05 0.55 0.43 0.40]);
title(app.ui.origAxes, '原始图像', 'FontWeight', 'bold');

app.ui.blockAxes = axes('Parent', parent, 'Position', [0.55 0.55 0.40 0.40]);
title(app.ui.blockAxes, '切块预览', 'FontWeight', 'bold');

app.ui.contourAxes = axes('Parent', parent, 'Position', [0.05 0.05 0.43 0.45]);
title(app.ui.contourAxes, '密度等值线图', 'FontWeight', 'bold');

app.ui.interpolatedAxes = axes('Parent', parent, 'Position', [0.55 0.05 0.40 0.45]);
title(app.ui.interpolatedAxes, '平滑等值线图', 'FontWeight', 'bold');
end

% -------------------------------------------------------------------------
% FIX: 接收 fig 作为参数（不再依赖工作区中不存在的 fig 变量）
%      并且返回 app 以保存 ui 句柄
function app = createControlWidgets(app, parent)
fig = app.fig;   % <-- FIX: 从 app 取得 fig

% 高度方向块数
uicontrol('Parent', parent, 'Style', 'text', 'Position', [20 450 120 25], ...
    'String', '高度方向块数:', 'FontSize', 11, 'HorizontalAlignment', 'left');
app.ui.heightBlocksSlider = uicontrol('Parent', parent, 'Style', 'slider', ...
    'Position', [140 450 150 25], 'Min', 5, 'Max', 200, 'Value', 78, ...
    'SliderStep', [1/195, 10/195], ...
    'BackgroundColor', [0.9 0.9 0.9], ...
    'Callback', {@sliderCallback, fig});          % <-- FIX: 连接回调

app.ui.heightBlocksValue = uicontrol('Parent', parent, 'Style', 'edit', ...
    'Position', [300 450 50 25], 'String', '78', 'BackgroundColor', 'white', ...
    'Callback', {@blockCountInputCallback, fig}); % <-- FIX: 连接回调

% 宽度方向块数
uicontrol('Parent', parent, 'Style', 'text', 'Position', [20 410 120 25], ...
    'String', '宽度方向块数:', 'FontSize', 11, 'HorizontalAlignment', 'left');
app.ui.widthBlocksSlider = uicontrol('Parent', parent, 'Style', 'slider', ...
    'Position', [140 410 150 25], 'Min', 5, 'Max', 100, 'Value', 40, ...
    'SliderStep', [1/95, 5/95], ...
    'BackgroundColor', [0.9 0.9 0.9], ...
    'Callback', {@sliderCallback, fig});          % <-- FIX: 连接回调

app.ui.widthBlocksValue = uicontrol('Parent', parent, 'Style', 'edit', ...
    'Position', [300 410 50 25], 'String', '40', 'BackgroundColor', 'white', ...
    'Callback', {@blockCountInputCallback, fig}); % <-- FIX: 连接回调

% 颜色映射
uicontrol('Parent', parent, 'Style', 'text', 'Position', [20 370 120 25], ...
    'String', '颜色映射:', 'FontSize', 11, 'HorizontalAlignment', 'left');
app.ui.colormapDropdown = uicontrol('Parent', parent, 'Style', 'popupmenu', ...
    'Position', [140 370 150 25], 'String', {'parula','jet','hot','cool','gray'}, ...
    'Value', 1, 'BackgroundColor', 'white', ...
    'Callback', {@redrawOnlyCallback, fig});      % <-- FIX: 连接回调

% 等值线条数
uicontrol('Parent', parent, 'Style', 'text', 'Position', [20 330 120 25], ...
    'String', '等值线条数:', 'FontSize', 11, 'HorizontalAlignment', 'left');
app.ui.contourSlider = uicontrol('Parent', parent, 'Style', 'slider', ...
    'Position', [140 330 150 25], 'Min', 2, 'Max', 30, 'Value', 8, ...
    'SliderStep', [1/28, 3/28], ...
    'BackgroundColor', [0.9 0.9 0.9], ...
    'Callback', {@contourLevelCallback, fig});    % <-- FIX: 连接回调

app.ui.contourValue = uicontrol('Parent', parent, 'Style', 'edit', ...
    'Position', [300 330 50 25], 'String', '8', 'BackgroundColor', 'white', ...
    'Callback', {@contourLevelCallback, fig});    % <-- FIX: 连接回调

% 高级参数面板
advancedPanel = uipanel('Parent', parent, 'Position', [0.05 0.25 0.90 0.20], ...
    'Title', '高级参数', 'FontSize', 10);

% 平滑因子
uicontrol('Parent', advancedPanel, 'Style', 'text', 'Position', [10 45 80 20], ...
    'String', '平滑因子:', 'FontSize', 10);
app.ui.smoothFactor = uicontrol('Parent', advancedPanel, 'Style', 'slider', ...
    'Position', [90 45 100 20], 'Min', 0.1, 'Max', 2.0, 'Value', 0.8, ...
    'BackgroundColor', [0.9 0.9 0.9], ...
    'Callback', {@redrawOnlyCallback, fig});      % <-- FIX: 连接回调

app.ui.smoothValue = uicontrol('Parent', advancedPanel, 'Style', 'edit', ...
    'Position', [200 45 50 20], 'String', '0.8', 'BackgroundColor', 'white');

% 缓存策略
uicontrol('Parent', advancedPanel, 'Style', 'text', 'Position', [10 15 80 20], ...
    'String', '缓存策略:', 'FontSize', 10);
app.ui.cacheStrategy = uicontrol('Parent', advancedPanel, 'Style', 'popupmenu', ...
    'Position', [90 15 160 20], 'String', {'智能缓存','始终计算','仅缓存图像'}, ...
    'Value', 1, 'BackgroundColor', 'white');

% 分析结果显示区域
app.ui.resultText = uicontrol('Parent', parent, 'Style', 'listbox', ...
    'Position', [20 190 330 120], ...
    'String', {'分析结果将显示在这里...'}, ...
    'HorizontalAlignment', 'left', ...
    'FontSize', 10, ...
    'BackgroundColor', [0.95 0.95 0.95], ...
    'Enable', 'inactive');

% 按钮组
uicontrol('Parent', parent, 'Style', 'pushbutton', ...
    'Position', [20 150 100 30], 'String', '加载图像', ...
    'FontSize', 11, 'BackgroundColor', [0.8 0.9 1], ...
    'Callback', {@loadImageCallback, fig});       % <-- FIX: fig 来自 app.fig

uicontrol('Parent', parent, 'Style', 'pushbutton', ...
    'Position', [130 150 100 30], 'String', '批量处理', ...
    'FontSize', 11, 'BackgroundColor', [0.9 0.9 0.8], ...
    'Callback', {@batchProcessCallback, fig});

uicontrol('Parent', parent, 'Style', 'pushbutton', ...
    'Position', [240 150 100 30], 'String', '保存结果', ...
    'FontSize', 11, 'BackgroundColor', [0.8 1 0.8], ...
    'Callback', {@saveResultsCallback, fig});

uicontrol('Parent', parent, 'Style', 'pushbutton', ...
    'Position', [20 110 150 30], 'String', '生成分析报告', ...
    'FontSize', 11, 'BackgroundColor', [1 0.9 0.8], ...
    'Callback', {@generateReportCallback, fig});

uicontrol('Parent', parent, 'Style', 'pushbutton', ...
    'Position', [180 110 160 30], 'String', '导出矢量图', ...
    'FontSize', 11, 'BackgroundColor', [1 0.8 0.9], ...
    'Callback', {@exportVectorCallback, fig});

% 开始分析按钮
uicontrol('Parent', parent, 'Style', 'pushbutton', ...
    'Position', [20 70 320 30], 'String', '▶  开始分析', ...
    'FontSize', 12, 'FontWeight', 'bold', 'BackgroundColor', [0.7 0.9 0.7], ...
    'Callback', {@runAnalysisNow, fig});
end

% =========================================================================
%  菜单栏
% =========================================================================
function createMenuBar(app)
fig = app.fig;

fileMenu = uimenu(fig, 'Label', '文件');
uimenu(fileMenu, 'Label', '加载图像',    'Callback', {@loadImageCallback,    fig});
uimenu(fileMenu, 'Label', '批量处理',    'Callback', {@batchProcessCallback, fig});
uimenu(fileMenu, 'Label', '加载配置文件','Callback', {@loadConfigCallback,   fig});
uimenu(fileMenu, 'Label', '保存配置',    'Callback', {@saveConfigCallback,   fig});
uimenu(fileMenu, 'Label', '导出图像',    'Separator','on', 'Callback', {@exportImageCallback,    fig});
uimenu(fileMenu, 'Label', '导出数据',    'Callback', {@exportDataCallback,   fig});
uimenu(fileMenu, 'Label', '导出报告',    'Callback', {@generateReportCallback,fig});
uimenu(fileMenu, 'Label', '退出',        'Separator','on', 'Callback', 'close(gcf)');

editMenu = uimenu(fig, 'Label', '编辑');
uimenu(editMenu, 'Label', '参数设置',    'Callback', {@editConfigCallback,   fig});
uimenu(editMenu, 'Label', '颜色映射设置','Callback', {@editColormapCallback, fig});

analyzeMenu = uimenu(fig, 'Label', '分析');
uimenu(analyzeMenu, 'Label', '开始分析',  'Callback', {@runAnalysisNow,             fig});
uimenu(analyzeMenu, 'Label', '智能推荐',  'Callback', {@smartRecommendCallback,     fig});
uimenu(analyzeMenu, 'Label', '多尺度分析','Callback', {@multiscaleAnalysisCallback, fig});

viewMenu = uimenu(fig, 'Label', '视图');
uimenu(viewMenu, 'Label', '显示日志', 'Callback', {@showLogCallback,   fig});
uimenu(viewMenu, 'Label', '重置视图', 'Callback', {@resetViewCallback, fig});

helpMenu = uimenu(fig, 'Label', '帮助');
uimenu(helpMenu, 'Label', '使用说明', 'Callback', {@showHelpCallback,  fig});
uimenu(helpMenu, 'Label', '关于',     'Callback', {@showAboutCallback, fig});
end

% =========================================================================
%  统计计算
% =========================================================================
function stats = calculateStatistics(densityMatrix)
stats = struct('mean',0,'std',0,'min',0,'max',0,...
               'entropy',0,'skewness',0,'kurtosis',0);
if isempty(densityMatrix), return; end
vals = densityMatrix(:);
stats.mean     = mean(vals);
stats.std      = std(vals);
stats.min      = min(vals);
stats.max      = max(vals);
stats.entropy  = calculateEntropy(densityMatrix);
stats.skewness = skewness(vals);
stats.kurtosis = kurtosis(vals);
end

% =========================================================================
%  矢量图导出
% =========================================================================
function exportVectorGraphics(ax, filePath, fmt)
if nargin < 3, fmt = 'pdf'; end
try
    tmpFig = figure('Visible','off','Color','w','PaperPositionMode','auto');
    newAx  = copyobj(ax, tmpFig);
    set(newAx, 'Position', [0.13 0.11 0.775 0.815]);
    switch lower(fmt)
        case 'pdf', print(tmpFig, filePath, '-dpdf',  '-painters');
        case 'eps', print(tmpFig, filePath, '-depsc', '-painters');
        case 'svg', print(tmpFig, filePath, '-dsvg',  '-painters');
        case 'emf', print(tmpFig, filePath, '-dmeta');
        otherwise,  error('不支持的矢量格式: %s', fmt);
    end
    close(tmpFig);
catch ME
    if exist('tmpFig','var') && ishandle(tmpFig), close(tmpFig); end
    rethrow(ME);
end
end

% =========================================================================
%  多尺度分析
% =========================================================================
function [multiscaleResult, recommendations] = multiscaleAnalysis(img)
[height, width] = size(img);
scales = [5, 10, 20, 30, 50, 80, 100];
scales = scales(scales <= min(height/5, width/5));
results = cell(length(scales), 1);
scores  = zeros(length(scales), 1);
for i = 1:length(scales)
    nH = scales(i);
    nW = max(1, round(nH * width / height));
    dm = calculateDensity(img, ceil(height/nH), ceil(width/nW));
    result = struct();
    result.scale       = scales(i);
    result.blocks      = [nH, nW];
    result.blockSize   = [ceil(height/nH), ceil(width/nW)];
    result.densityMatrix = dm;
    result.stats       = calculateStatistics(dm);
    result.score       = evaluateBlockSize(dm, ceil(height/nH), [height, width]);
    results{i}  = result;
    scores(i)   = result.score;
end
[~, bestIdx]   = max(scores);
recommendations.bestScale  = scales(bestIdx);
recommendations.bestBlocks = results{bestIdx}.blocks;
recommendations.bestScore  = scores(bestIdx);
recommendations.allScales  = scales;
recommendations.allScores  = scores;
recommendations.results    = results;
multiscaleResult = recommendations;
end

% =========================================================================
%  智能推荐
% =========================================================================
function [recommendation, confidence] = smartRecommendation(img, densityMatrix)
[height, width] = size(img);
features = extractImageFeatures(img);
if ~isempty(densityMatrix)
    extractDensityFeatures(densityMatrix); %#ok (side-effect-free; kept for future use)
end
recommendation = struct();
if features.isTextured
    recommendation.blocksH = round(features.complexity * 50 + 30);
else
    recommendation.blocksH = round(features.complexity * 30 + 20);
end
recommendation.blocksH = max(5, min(200, recommendation.blocksH));
recommendation.blocksW = max(1, round(recommendation.blocksH * width / height));
if features.hasHighContrast
    recommendation.contourLevels = 15;
else
    recommendation.contourLevels = 8;
end
if features.isNoisy
    recommendation.smoothFactor = 1.2;
else
    recommendation.smoothFactor = 0.6;
end
confidence = features.confidence;
end

function features = extractImageFeatures(img)
features = struct();
[gx, gy] = gradient(double(img));
gradMag  = sqrt(gx.^2 + gy.^2);
features.complexity = min(1, mean(gradMag(:)) * 2);

% FIX: graycomatrix requires uint8; convert logical -> uint8 first
imgU8 = uint8(img) * 255;
glcm  = graycomatrix(imgU8, 'Offset', [0 1; -1 1; -1 0; -1 -1]);
stats = graycoprops(glcm);
features.texture      = mean([stats.Contrast]);
features.isTextured   = features.texture > 0.5;
features.contrast     = (max(img(:)) - min(img(:))) / (max(img(:)) + min(img(:)) + eps);
features.hasHighContrast = features.contrast > 0.7;
noiseEst              = estimateNoise(img);
features.isNoisy      = noiseEst > 0.05;
features.confidence   = 0.5 + 0.3*features.complexity + 0.2*(1 - noiseEst);
end

function noiseEst = estimateNoise(img)
laplacian = [0 -1 0; -1 4 -1; 0 -1 0];
filtered  = imfilter(double(img), laplacian, 'replicate');
noiseEst  = std(filtered(:)) / (max(img(:)) - min(img(:)) + eps);
end

function features = extractDensityFeatures(densityMatrix)
features = struct();
features.mean         = mean(densityMatrix(:));
features.std          = std(densityMatrix(:));
features.entropy      = calculateEntropy(densityMatrix);
features.gradientMean = mean(abs(gradient(densityMatrix)), 'all');
end

% =========================================================================
%  批量处理回调
% =========================================================================
function batchProcessCallback(~, ~, fig)
app = get(fig, 'UserData');
inputFolder = uigetdir(pwd, '选择要批量处理的图像文件夹');
if isequal(inputFolder, 0), return; end
outputFolder = uigetdir(pwd, '选择结果保存文件夹');
if isequal(outputFolder, 0), return; end

progressDlg = uiprogressdlg(uifigure, ...
    'Title',   '批量处理', ...
    'Message', '准备批量处理...', ...
    'Indeterminate', 'on');

try
    processor = BatchProcessor(app.logger, app.config);
    processor.setInputFolder(inputFolder);
    processor.setOutputFolder(outputFolder);

    % FIX: 正确更新进度对话框属性
    processor.progressCallback = @(progress, message) ...
        assignProgressDlg(progressDlg, progress, message);

    processor.start();
    processor.exportReport();

    summary = processor.getSummary();
    msg = sprintf('批量处理完成！\n\n总文件数: %d\n成功: %d\n失败: %d\n平均密度: %.3f\n耗时: %.2f秒', ...
        summary.totalFiles, summary.successful, summary.failed, ...
        summary.avgDensity, summary.elapsedTime);

    uialert(fig, msg, '处理完成', 'Icon', 'success');
    app.logger.info('批量处理完成', msg);

catch ME
    uialert(fig, ME.message, '处理错误', 'Icon', 'error');
    app.logger.logError('批量处理失败', ME.message);
end

close(progressDlg);
set(fig, 'UserData', app);
end

function assignProgressDlg(dlg, value, message)
% FIX: 安全地更新 uiprogressdlg
try
    dlg.Value   = value;
    dlg.Message = message;
catch
end
end

% =========================================================================
%  报告生成回调
% =========================================================================
function generateReportCallback(~, ~, fig)
app = get(fig, 'UserData');
if ~app.imageLoaded
    uialert(fig, '请先加载图像', '无法生成报告', 'Icon', 'error');
    return;
end
[fileName, pathName] = uiputfile( ...
    {'*.pdf','PDF文件'; '*.html','HTML文件'; '*.txt','文本文件'}, ...
    '保存分析报告', ['density_report_' nowStr()]);
if isequal(fileName, 0), return; end
reportPath = fullfile(pathName, fileName);
[~, ~, ext] = fileparts(fileName);
try
    switch lower(ext)
        case '.pdf',  generatePDFReport(app, reportPath);
        case '.html', generateHTMLReport(app, reportPath);
        otherwise,    generateTextReport(app, reportPath);
    end
    uialert(fig, sprintf('报告已保存到:\n%s', reportPath), '保存成功', 'Icon', 'success');
    app.logger.info('报告生成成功', reportPath);
catch ME
    uialert(fig, ME.message, '生成报告失败', 'Icon', 'error');
    app.logger.logError('报告生成失败', ME.message);
end
set(fig, 'UserData', app);
end

% -------------------------------------------------------------------------
function generateTextReport(app, filePath)
fid = fopen(filePath, 'w', 'n', 'UTF-8');
if fid == -1, error('无法创建报告文件'); end
try
    fprintf(fid, '========================================\n');
    fprintf(fid, '密度分布分析报告\n系统版本: %s\n', app.version);
    fprintf(fid, '========================================\n\n');
    fprintf(fid, '生成时间: %s\n\n', nowStr());
    [h, w] = size(app.originalImage);
    fprintf(fid, '1. 图像信息\n----------------------------------------\n');
    fprintf(fid, '图像尺寸: %d x %d 像素\n图像类型: 二值图像\n\n', h, w);
    fprintf(fid, '2. 分析参数\n----------------------------------------\n');
    fprintf(fid, '当前块数: %d x %d\n', app.lastNH, app.lastNW);
    fprintf(fid, '块大小: %d x %d 像素\n', app.blockSize(1), app.blockSize(2));
    fprintf(fid, '等值线条数: %d\n\n', round(get(app.ui.contourSlider, 'Value')));
    stats = calculateStatistics(app.densityMatrix);
    fprintf(fid, '3. 密度统计\n----------------------------------------\n');
    fprintf(fid, '平均值: %.4f\n标准差: %.4f\n最小值: %.4f\n最大值: %.4f\n', ...
        stats.mean, stats.std, stats.min, stats.max);
    fprintf(fid, '信息熵: %.4f\n偏度: %.4f\n峰度: %.4f\n\n', ...
        stats.entropy, stats.skewness, stats.kurtosis);
    fprintf(fid, '4. 推荐参数\n----------------------------------------\n');
    fprintf(fid, '综合推荐块数: %d x %d\n', app.bestBlockSize(1), app.bestBlockSize(2));
    if isfield(app,'detailBlockSize')
        fprintf(fid, '详细分布推荐: %d x %d\n', app.detailBlockSize(1), app.detailBlockSize(2));
    end
    if isfield(app,'densityChangeBlockSize')
        fprintf(fid, '密度变化推荐: %d x %d\n\n', app.densityChangeBlockSize(1), app.densityChangeBlockSize(2));
    end
    fprintf(fid, '5. 分析结论\n----------------------------------------\n');
    if     stats.mean < 0.1, fprintf(fid, '白色像素比例较低，密度分布稀疏。建议增加块数。\n');
    elseif stats.mean < 0.5, fprintf(fid, '白色像素比例适中，当前参数设置合理。\n');
    else,                    fprintf(fid, '白色像素比例较高，建议适当减少块数。\n');
    end
    fclose(fid);
catch ME
    fclose(fid);
    rethrow(ME);
end
end

% -------------------------------------------------------------------------
function generateHTMLReport(app, filePath)
fid = fopen(filePath, 'w', 'n', 'UTF-8');
if fid == -1, error('无法创建报告文件'); end
try
    stats  = calculateStatistics(app.densityMatrix);
    [h, w] = size(app.originalImage);
    fprintf(fid, '<!DOCTYPE html>\n<html>\n<head><meta charset="UTF-8">');
    fprintf(fid, '<title>密度分布分析报告</title>\n<style>\n');
    fprintf(fid, 'body{font-family:Arial,sans-serif;margin:40px}');
    fprintf(fid, 'h1{color:#2c3e50}h2{color:#34495e;border-bottom:2px solid #eee}');
    fprintf(fid, 'table{border-collapse:collapse;width:100%%}');
    fprintf(fid, 'th,td{border:1px solid #ddd;padding:8px;text-align:left}');
    fprintf(fid, 'th{background-color:#4CAF50;color:white}');
    fprintf(fid, '.sv{font-weight:bold;color:#e74c3c}\n</style></head>\n<body>\n');
    fprintf(fid, '<h1>密度分布分析报告</h1>');
    fprintf(fid, '<p><strong>版本:</strong> %s &nbsp; <strong>时间:</strong> %s</p>\n', app.version, nowStr());
    fprintf(fid, '<h2>1. 图像信息</h2><table><tr><th>属性</th><th>值</th></tr>');
    fprintf(fid, '<tr><td>尺寸</td><td>%d x %d 像素</td></tr>', h, w);
    fprintf(fid, '<tr><td>类型</td><td>二值图像</td></tr></table>\n');
    fprintf(fid, '<h2>2. 密度统计</h2><table><tr><th>统计量</th><th>值</th></tr>');
    fields = {'mean','std','min','max','entropy','skewness','kurtosis'};
    labels = {'均值','标准差','最小值','最大值','信息熵','偏度','峰度'};
    for k = 1:numel(fields)
        fprintf(fid, '<tr><td>%s</td><td class="sv">%.4f</td></tr>', labels{k}, stats.(fields{k}));
    end
    fprintf(fid, '</table>\n</body></html>\n');
    fclose(fid);
catch ME
    fclose(fid);
    rethrow(ME);
end
end

% -------------------------------------------------------------------------
function generatePDFReport(app, filePath)
try
    import mlreportgen.dom.*;    %#ok<IMPO>
    import mlreportgen.report.*; %#ok<IMPO>
    rpt    = Report(filePath, 'pdf');
    tp     = TitlePage();
    tp.Title    = '密度分布分析报告';
    tp.Subtitle = sprintf('系统版本: %s', app.version);
    tp.Author   = '系统自动生成';
    add(rpt, tp);
    add(rpt, TableOfContents());
    [h, w]  = size(app.originalImage);
    ch1     = Chapter('图像信息');
    data    = {'属性','值'; '图像尺寸', sprintf('%d x %d 像素',h,w); '图像类型','二值图像'};
    tbl     = BaseTable(data); tbl.Title = '图像属性';
    add(ch1, tbl); add(rpt, ch1);
    stats   = calculateStatistics(app.densityMatrix);
    ch2     = Chapter('密度统计');
    data    = {'统计量','值';
               '平均值',  sprintf('%.4f',stats.mean);
               '标准差',  sprintf('%.4f',stats.std);
               '最小值',  sprintf('%.4f',stats.min);
               '最大值',  sprintf('%.4f',stats.max);
               '信息熵',  sprintf('%.4f',stats.entropy)};
    tbl     = BaseTable(data); tbl.Title = '密度统计信息';
    add(ch2, tbl); add(rpt, ch2);
    close(rpt);
catch ME
    warning('PDF报告生成失败，回退到文本格式: %s', ME.message);
    generateTextReport(app, strrep(filePath, '.pdf', '.txt'));
end
end

% =========================================================================
%  矢量图导出回调
% =========================================================================
function exportVectorCallback(~, ~, fig)
app = get(fig, 'UserData');
if ~app.imageLoaded
    uialert(fig, '请先加载图像', '无法导出', 'Icon', 'error'); return;
end
formats = {'PDF文件 (*.pdf)','EPS文件 (*.eps)','SVG文件 (*.svg)','EMF文件 (*.emf)'};
[fileName, pathName, idx] = uiputfile(formats, '导出矢量图', ['density_plot_' nowStr()]);
if isequal(fileName, 0), return; end
formatMap = {'pdf','eps','svg','emf'};
fmt      = formatMap{idx};
filePath = fullfile(pathName, fileName);
axesChoice = menu('选择要导出的图形：', ...
    '密度等值线图','平滑等值线图','切块预览图','全部图形','取消');
if axesChoice == 5 || axesChoice == 0, return; end
try
    if axesChoice == 1
        exportVectorGraphics(app.ui.contourAxes, filePath, fmt);
    elseif axesChoice == 2
        exportVectorGraphics(app.ui.interpolatedAxes, filePath, fmt);
    elseif axesChoice == 3
        exportVectorGraphics(app.ui.blockAxes, filePath, fmt);
    else
        [~, name, ext] = fileparts(filePath);
        exportVectorGraphics(app.ui.contourAxes,      fullfile(pathName,[name '_contour' ext]), fmt);
        exportVectorGraphics(app.ui.interpolatedAxes, fullfile(pathName,[name '_smooth'  ext]), fmt);
        exportVectorGraphics(app.ui.blockAxes,        fullfile(pathName,[name '_preview' ext]), fmt);
    end
    uialert(fig, sprintf('矢量图已导出到:\n%s', filePath), '导出成功', 'Icon', 'success');
    app.logger.info('矢量图导出成功', filePath);
catch ME
    uialert(fig, ME.message, '导出失败', 'Icon', 'error');
    app.logger.logError('矢量图导出失败', ME.message);
end
set(fig, 'UserData', app);
end

% =========================================================================
%  智能推荐回调
% =========================================================================
function smartRecommendCallback(~, ~, fig)
app = get(fig, 'UserData');
if ~app.imageLoaded
    uialert(fig, '请先加载图像', '无法推荐', 'Icon', 'error'); return;
end
try
    [rec, confidence] = smartRecommendation(app.originalImage, app.densityMatrix);
    msg = sprintf(['智能分析推荐:\n\n推荐块数: %d x %d\n推荐等值线条数: %d\n' ...
        '推荐平滑因子: %.1f\n\n推荐置信度: %.1f%%\n\n是否应用这些推荐参数?'], ...
        rec.blocksH, rec.blocksW, rec.contourLevels, rec.smoothFactor, confidence*100);
    answer = uiconfirm(fig, msg, '智能推荐', ...
        'Options',{'应用','取消'}, 'DefaultOption',1, 'CancelOption',2);
    if strcmp(answer, '应用')
        set(app.ui.heightBlocksSlider, 'Value', rec.blocksH);
        set(app.ui.widthBlocksSlider,  'Value', rec.blocksW);
        set(app.ui.contourSlider,      'Value', rec.contourLevels);
        set(app.ui.smoothFactor,       'Value', rec.smoothFactor);
        set(app.ui.heightBlocksValue,  'String', num2str(rec.blocksH));
        set(app.ui.widthBlocksValue,   'String', num2str(rec.blocksW));
        set(app.ui.contourValue,       'String', num2str(rec.contourLevels));
        set(app.ui.smoothValue,        'String', num2str(rec.smoothFactor));
        runAnalysisNow([], [], fig);
    end
catch ME
    uialert(fig, ME.message, '推荐失败', 'Icon', 'error');
    app.logger.logError('智能推荐失败', ME.message);
end
set(fig, 'UserData', app);
end

% =========================================================================
%  多尺度分析回调
% =========================================================================
function multiscaleAnalysisCallback(~, ~, fig)
app = get(fig, 'UserData');
if ~app.imageLoaded
    uialert(fig, '请先加载图像', '无法分析', 'Icon', 'error'); return;
end
progressDlg = uiprogressdlg(uifigure, ...
    'Title','多尺度分析','Message','正在进行多尺度分析...','Indeterminate','on');
try
    result = multiscaleAnalysis(app.originalImage);
    close(progressDlg);
    createResultFigure(result, app);
    app.logger.info('多尺度分析完成', sprintf('最佳块数:%dx%d',result.bestBlocks(1),result.bestBlocks(2)));
catch ME
    close(progressDlg);
    uialert(fig, ME.message, '分析失败', 'Icon', 'error');
    app.logger.logError('多尺度分析失败', ME.message);
end
set(fig, 'UserData', app);
end

function createResultFigure(result, ~)
fig2 = figure('Name','多尺度分析结果','Position',[200 200 1000 600]);
ax1  = subplot(2,2,1,'Parent',fig2);
plot(ax1, result.allScales, result.allScores, 'b-o', 'LineWidth',2);
hold(ax1,'on');
plot(ax1, result.bestScale, result.bestScore, 'ro', 'MarkerSize',10,'LineWidth',2);
xlabel(ax1,'尺度（块数）'); ylabel(ax1,'综合得分');
title(ax1,'尺度-得分曲线'); legend(ax1,'得分','最佳点'); grid(ax1,'on');

bestResult = result.results{result.allScales == result.bestScale};
ax2 = subplot(2,2,2,'Parent',fig2);
imagesc(ax2, bestResult.densityMatrix);
colormap(ax2,'jet'); colorbar(ax2);
title(ax2, sprintf('最佳密度图 (%dx%d块)', bestResult.blocks(1), bestResult.blocks(2)));

ax3   = subplot(2,2,3,'Parent',fig2);
allR  = [result.results{:}];
sts   = [allR.stats];
plot(ax3, result.allScales, [sts.mean],    'r-o','LineWidth',1.5); hold(ax3,'on');
plot(ax3, result.allScales, [sts.std],     'g-s','LineWidth',1.5);
plot(ax3, result.allScales, [sts.entropy], 'b-^','LineWidth',1.5);
xlabel(ax3,'尺度'); ylabel(ax3,'统计量');
title(ax3,'统计量随尺度变化'); legend(ax3,'均值','标准差','熵','Location','best'); grid(ax3,'on');

ax4 = subplot(2,2,4,'Parent',fig2); axis(ax4,'off');
text(0.1,0.9,'分析结果总结：',           'FontSize',12,'FontWeight','bold','Parent',ax4);
text(0.1,0.8,sprintf('最佳块数: %d x %d',result.bestBlocks(1),result.bestBlocks(2)),'FontSize',11,'Parent',ax4);
text(0.1,0.7,sprintf('最佳得分: %.3f',result.bestScore),  'FontSize',11,'Parent',ax4);
text(0.1,0.6,sprintf('块大小: %d x %d px',bestResult.blockSize(1),bestResult.blockSize(2)),'FontSize',11,'Parent',ax4);
text(0.1,0.5,sprintf('密度均值: %.3f',bestResult.stats.mean),  'FontSize',11,'Parent',ax4);
text(0.1,0.4,sprintf('密度熵: %.3f',  bestResult.stats.entropy),'FontSize',11,'Parent',ax4);
end

% =========================================================================
%  配置回调
% =========================================================================
function loadConfigCallback(~, ~, fig)
app = get(fig, 'UserData');
[fileName, pathName] = uigetfile('*.mat', '选择配置文件');
if isequal(fileName, 0), return; end
try
    app.config = ConfigManager.loadConfig(fullfile(pathName, fileName));
    applyConfig(app);
    uialert(fig, '配置文件加载成功', '成功', 'Icon','success');
    app.logger.info('配置文件加载成功', fullfile(pathName,fileName));
catch ME
    uialert(fig, ME.message, '加载失败', 'Icon','error');
    app.logger.logError('配置文件加载失败', ME.message);
end
set(fig, 'UserData', app);
end

function saveConfigCallback(~, ~, fig)
app = get(fig, 'UserData');
[fileName, pathName] = uiputfile('*.mat', '保存配置文件', 'density_config.mat');
if isequal(fileName, 0), return; end
try
    app.config.analysis.defaultBlocksH = round(get(app.ui.heightBlocksSlider,'Value'));
    app.config.analysis.defaultBlocksW = round(get(app.ui.widthBlocksSlider, 'Value'));
    app.config.analysis.contourLevels  = round(get(app.ui.contourSlider,     'Value'));
    app.config.analysis.smoothFactor   = get(app.ui.smoothFactor, 'Value');
    colormapNames = {'parula','jet','hot','cool','gray'};
    app.config.display.colormap = colormapNames{get(app.ui.colormapDropdown,'Value')};
    ConfigManager.saveConfig(app.config, fullfile(pathName, fileName));
    uialert(fig, '配置文件保存成功', '成功', 'Icon','success');
    app.logger.info('配置文件保存成功');
catch ME
    uialert(fig, ME.message, '保存失败', 'Icon','error');
    app.logger.logError('配置文件保存失败', ME.message);
end
set(fig, 'UserData', app);
end

function editConfigCallback(~, ~, fig)
app = get(fig, 'UserData');
d = uifigure('Name','参数设置','Position',[500 300 400 500]);

uilabel(d,'Position',[20 450 150 20],'Text','分析参数','FontWeight','bold');
uilabel(d,'Position',[30 420 100 20],'Text','最小块数:');
minBE  = uieditfield(d,'numeric','Position',[140 420 100 20],'Value',app.config.analysis.minBlocks,'Limits',[1 10]);
uilabel(d,'Position',[30 390 100 20],'Text','最大块数(H):');
maxHE  = uieditfield(d,'numeric','Position',[140 390 100 20],'Value',app.config.analysis.maxBlocksH,'Limits',[10 500]);
uilabel(d,'Position',[30 360 100 20],'Text','最大块数(W):');
maxWE  = uieditfield(d,'numeric','Position',[140 360 100 20],'Value',app.config.analysis.maxBlocksW,'Limits',[10 300]);
uilabel(d,'Position',[30 330 100 20],'Text','平滑因子:');
smE    = uieditfield(d,'numeric','Position',[140 330 100 20],'Value',app.config.analysis.smoothFactor,'Limits',[0.1 2.0]);

uilabel(d,'Position',[20 280 150 20],'Text','显示参数','FontWeight','bold');
uilabel(d,'Position',[30 250 100 20],'Text','颜色映射:');
cmDrop = uidropdown(d,'Position',[140 250 150 20],'Items',{'parula','jet','hot','cool','gray'},'Value',app.config.display.colormap);

uilabel(d,'Position',[30 220 100 20],'Text','网格颜色 [r g b]:');
% FIX: 使用文本框而不是 eval；解析时用 str2num
gcEdit = uieditfield(d,'text','Position',[140 220 150 20],'Value',mat2str(app.config.display.gridColor));

uilabel(d,'Position',[20 170 150 20],'Text','导出参数','FontWeight','bold');
uilabel(d,'Position',[30 140 100 20],'Text','图像格式:');
fmtDrop = uidropdown(d,'Position',[140 140 150 20],'Items',{'png','jpg','tif','bmp'},'Value',app.config.export.imageFormat);
uilabel(d,'Position',[30 110 100 20],'Text','分辨率(DPI):');
resE   = uieditfield(d,'numeric','Position',[140 110 100 20],'Value',app.config.export.imageResolution,'Limits',[72 600]);

uibutton(d,'Position',[100 30 100 30],'Text','保存','ButtonPushedFcn',@(~,~) doSave());
uibutton(d,'Position',[220 30 100 30],'Text','取消','ButtonPushedFcn',@(~,~) delete(d));

    function doSave()
        try
            app.config.analysis.minBlocks    = minBE.Value;
            app.config.analysis.maxBlocksH   = maxHE.Value;
            app.config.analysis.maxBlocksW   = maxWE.Value;
            app.config.analysis.smoothFactor = smE.Value;
            app.config.display.colormap      = cmDrop.Value;
            % FIX: 安全解析 gridColor，不使用 eval
            parsed = str2num(gcEdit.Value); %#ok<ST2NM>
            if numel(parsed) == 3
                app.config.display.gridColor = parsed;
            end
            app.config.export.imageFormat     = fmtDrop.Value;
            app.config.export.imageResolution = resE.Value;
            applyConfig(app);
            ConfigManager.saveConfig(app.config);
            app.logger.info('参数配置已更新');
            delete(d);
            uialert(fig, '参数配置已更新', '成功', 'Icon','success');
        catch ME
            uialert(d, ME.message, '保存失败', 'Icon','error');
        end
        set(fig, 'UserData', app);
    end
end

function editColormapCallback(~, ~, fig)
app = get(fig, 'UserData');
d = uifigure('Name','颜色映射设置','Position',[500 400 300 200]);
uilabel(d,'Position',[20 150 100 20],'Text','选择颜色映射:');
cmDrop = uidropdown(d,'Position',[130 150 150 20],...
    'Items',{'parula','jet','hot','cool','gray','hsv','spring','summer','autumn','winter'},...
    'Value', app.config.display.colormap);
uilabel(d,'Position',[20 70 100 20],'Text','颜色数:');
levE = uieditfield(d,'numeric','Position',[130 70 100 20],'Value',64,'Limits',[8 256]);
uibutton(d,'Position',[50 20 80 30],'Text','预览','ButtonPushedFcn',@(~,~) doPreview());
uibutton(d,'Position',[150 20 80 30],'Text','应用','ButtonPushedFcn',@(~,~) doApply());
    function doPreview()
        pf = figure(100); colormap(pf, cmDrop.Value); colorbar; title('颜色映射预览'); %#ok<NASGU>
    end
    function doApply()
        colormapNames = {'parula','jet','hot','cool','gray'};
        idx = find(strcmp(colormapNames, cmDrop.Value), 1);
        if ~isempty(idx), set(app.ui.colormapDropdown,'Value',idx); end
        app.config.display.colormap = cmDrop.Value;
        app.logger.info('颜色映射已更新', cmDrop.Value);
        redrawOnlyCallback([], [], fig);
        delete(d);
    end
end

% =========================================================================
%  日志/视图/帮助回调
% =========================================================================
function showLogCallback(~, ~, fig)
app     = get(fig,'UserData');
logFig  = figure('Name','系统日志','Position',[600 300 800 500]);
entries = app.logger.getEntries();
if ~isempty(entries)
    data = cell(length(entries),3);
    for i = 1:length(entries)
        data{i,1} = entries{i}.timestamp;
        data{i,2} = entries{i}.level;
        data{i,3} = entries{i}.message;
    end
    uitable('Parent',logFig,'Data',data,'Position',[20 50 760 400],...
        'ColumnName',{'时间戳','级别','消息'},'ColumnWidth',{150,80,500});
end
uicontrol('Parent',logFig,'Style','pushbutton','Position',[20 10 100 30],'String','刷新',...
    'Callback',@(~,~) showLogCallback([],[],fig));
uicontrol('Parent',logFig,'Style','pushbutton','Position',[130 10 100 30],'String','清除日志',...
    'Callback',@(~,~) clearLog(app,logFig));
uicontrol('Parent',logFig,'Style','pushbutton','Position',[240 10 100 30],'String','导出日志',...
    'Callback',@(~,~) exportLog(app,logFig));
end

function clearLog(app, logFig)
app.logger.clear(); close(logFig);
showLogCallback([], [], app.fig);
app.logger.info('日志已清除');
end

function exportLog(app, logFig)
[fileName, pathName] = uiputfile('*.txt','导出日志','system_log.txt');
if ~isequal(fileName,0)
    app.logger.exportToFile(fullfile(pathName,fileName));
    uialert(logFig, '日志已导出', '导出成功', 'Icon','success');
end
end

function resetViewCallback(~, ~, fig)
app = get(fig,'UserData');
if app.imageLoaded
    imshow(app.originalImage, 'Parent', app.ui.origAxes);
    title(app.ui.origAxes,'原始图像');
    redrawOnlyCallback([], [], fig);
    app.logger.info('视图已重置');
end
end

function showHelpCallback(~, ~, fig)
helpText = sprintf(['密度分布分析与可视化系统使用说明：\n\n'...
    '1. 基本操作\n   - 点击"加载图像"选择图像文件\n'...
    '   - 使用滑块调整块数\n   - 选择颜色映射和等值线条数\n\n'...
    '2. 高级功能\n   - 批量处理：处理整个文件夹\n'...
    '   - 多尺度分析：自动评估最佳尺度\n'...
    '   - 智能推荐：基于图像特征推荐参数\n\n'...
    '3. 文件保存\n   - 保存图像、数据和完整报告\n'...
    '   - 支持多种图像格式和矢量格式']);
uialert(fig, helpText, '使用说明', 'Icon','info');
end

function showAboutCallback(~, ~, fig)
app = get(fig,'UserData');
uialert(fig, sprintf('密度分布分析与可视化系统\n版本: %s\n构建日期: %s', ...
    app.version, app.buildDate), '关于', 'Icon','info');
end

function exportImageCallback(~, ~, fig)
saveResultsCallback([], [], fig);
end

function exportDataCallback(~, ~, fig)
app = get(fig,'UserData');
if ~app.imageLoaded
    uialert(fig,'请先加载图像','无法导出','Icon','error'); return;
end
[fileName, pathName] = uiputfile(...
    {'*.mat','MATLAB数据文件';'*.csv','CSV文件'},...
    '导出数据',['density_data_' nowStr()]);
if isequal(fileName,0), return; end
filePath = fullfile(pathName,fileName);
[~,~,ext] = fileparts(fileName);
try
    switch lower(ext)
        case '.mat'
            exportData.densityMatrix = app.densityMatrix;
            exportData.blockSize     = app.blockSize;
            exportData.imageSize     = size(app.originalImage);
            exportData.stats         = calculateStatistics(app.densityMatrix);
            exportData.bestBlockSize = app.bestBlockSize;
            exportData.timestamp     = nowStr();
            exportData.version       = app.version;
            save(filePath,'exportData');
        case '.csv'
            % FIX: 替换废弃的 csvwrite
            writematrix(app.densityMatrix, filePath);
    end
    uialert(fig,sprintf('数据已导出到:\n%s',filePath),'导出成功','Icon','success');
    app.logger.info('数据导出成功',filePath);
catch ME
    uialert(fig,ME.message,'导出失败','Icon','error');
    app.logger.logError('数据导出失败',ME.message);
end
end

function applyConfig(app)
try
    if isfield(app.config,'analysis')
        set(app.ui.heightBlocksSlider,'Value',app.config.analysis.defaultBlocksH);
        set(app.ui.widthBlocksSlider, 'Value',app.config.analysis.defaultBlocksW);
        set(app.ui.heightBlocksValue, 'String',num2str(app.config.analysis.defaultBlocksH));
        set(app.ui.widthBlocksValue,  'String',num2str(app.config.analysis.defaultBlocksW));
        set(app.ui.contourSlider,     'Value',app.config.analysis.contourLevels);
        set(app.ui.contourValue,      'String',num2str(app.config.analysis.contourLevels));
        set(app.ui.smoothFactor,      'Value',app.config.analysis.smoothFactor);
        set(app.ui.smoothValue,       'String',num2str(app.config.analysis.smoothFactor));
    end
    if isfield(app.config,'display')
        colormapNames = {'parula','jet','hot','cool','gray'};
        idx = find(strcmp(colormapNames, app.config.display.colormap),1);
        if ~isempty(idx), set(app.ui.colormapDropdown,'Value',idx); end
    end
    runAnalysisNow([], [], app.fig);
catch ME
    app.logger.logError('应用配置失败', ME.message);
end
end

% =========================================================================
%  滑块 / 输入框回调
% =========================================================================
function sliderCallback(~, ~, fig)
app = get(fig,'UserData');
if isfield(app,'debounceTimer') && ~isempty(app.debounceTimer) && isvalid(app.debounceTimer)
    stop(app.debounceTimer); delete(app.debounceTimer);
end
app.debounceTimer = timer('ExecutionMode','singleShot','StartDelay',0.30,...
    'TimerFcn',{@runAnalysisNow, fig});
set(fig,'UserData',app);
start(app.debounceTimer);
end

function contourLevelCallback(src, ~, fig)
app = get(fig,'UserData');
if ~app.imageLoaded || isempty(app.densityMatrix), return; end

% FIX: determine authoritative value from whichever control fired the callback
if src == app.ui.contourSlider
    % Slider moved — slider is the source of truth
    nL = max(2, min(30, round(get(app.ui.contourSlider,'Value'))));
else
    % Edit box changed — parse the typed value
    inputVal = str2double(get(app.ui.contourValue,'String'));
    if isnan(inputVal)
        % Invalid text: revert to current slider value
        nL = round(get(app.ui.contourSlider,'Value'));
    else
        nL = max(2, min(30, round(inputVal)));
    end
end

% Keep slider and edit box in sync
set(app.ui.contourSlider, 'Value',  nL);
set(app.ui.contourValue,  'String', num2str(nL));
set(fig, 'UserData', app);
redrawOnlyCallback([], [], fig);
end

function redrawOnlyCallback(~, ~, fig)
app = get(fig,'UserData');
if ~app.imageLoaded || isempty(app.densityMatrix), return; end
colormapNames = {'parula','jet','hot','cool','gray'};
cmName = colormapNames{get(app.ui.colormapDropdown,'Value')};
nL     = round(get(app.ui.contourSlider,'Value'));
[height, width] = size(app.originalImage);
smoothFactor = get(app.ui.smoothFactor,'Value');
set(app.ui.smoothValue,'String',num2str(smoothFactor,'%.2f'));
updateContourPlot(app.densityMatrix, app.ui.contourAxes, cmName, ...
    app.blockSize(1), app.blockSize(2), [height,width], nL);
targetSize   = [min(height,400), min(width,400)];
interpMatrix = interpolateDensityMatrix(app.densityMatrix, targetSize, smoothFactor);
updateContourPlot(interpMatrix, app.ui.interpolatedAxes, cmName, 1, 1, targetSize, nL);
end

% =========================================================================
%  图像加载
% =========================================================================
function loadImageFromPath(fig, imagePath)
app = get(fig,'UserData');
if isempty(imagePath) || ~exist(imagePath,'file')
    set(app.ui.resultText,'String',{'图像文件未找到，请手动加载图像。'});
    set(fig,'UserData',app);
    app.logger.logWarning('图像加载失败','文件不存在');
    return;
end
try
    img = imread(imagePath);
    if size(img,3) > 1, img = rgb2gray(img); end
    uniqueVals = unique(img(:));
    if ~all(ismember(uniqueVals,[0 1])) && ~all(ismember(uniqueVals,[0 255]))
        img = imbinarize(img);
    else
        img = logical(img > 0);
    end
    app.originalImage     = img;
    app.imageLoaded       = true;
    app.imagePath         = imagePath;
    app.analysisImageHash = -1;
    app.lastNH            = -1;
    app.lastNW            = -1;
    imshow(img, 'Parent', app.ui.origAxes);
    title(app.ui.origAxes,'原始图像');
    set(app.ui.resultText,'String',{...
        sprintf('图像加载成功'),...
        sprintf('路径：%s', imagePath),...
        sprintf('尺寸：%dx%d', size(img,1), size(img,2))});
    app.logger.info('图像加载成功', sprintf('尺寸:%dx%d',size(img,1),size(img,2)));
catch ME
    set(app.ui.resultText,'String',{sprintf('图像加载失败：'), ME.message});
    app.imageLoaded   = false;
    app.originalImage = [];
    app.logger.logError('图像加载失败', ME.message);
end
set(fig,'UserData',app);
end

function loadImageCallback(~, ~, fig)
[fileName, pathName] = uigetfile(...
    {'*.tiff;*.tif','TIFF Files';'*.png','PNG Files';'*.*','All Files'},'选择图像文件');
if isequal(fileName,0), return; end
loadImageFromPath(fig, fullfile(pathName,fileName));
runAnalysisNow([], [], fig);
end

function blockCountInputCallback(~, ~, fig)
app = get(fig,'UserData');
try
    nH = str2double(get(app.ui.heightBlocksValue,'String'));
    nW = str2double(get(app.ui.widthBlocksValue, 'String'));
    if isnan(nH) || nH < 5 || nH > 200, nH = 78; end
    if isnan(nW) || nW < 5 || nW > 100, nW = 40; end
    nH = round(nH); nW = round(nW);
    set(app.ui.heightBlocksValue,  'String', num2str(nH));
    set(app.ui.widthBlocksValue,   'String', num2str(nW));
    set(app.ui.heightBlocksSlider, 'Value',  nH);
    set(app.ui.widthBlocksSlider,  'Value',  nW);
    set(fig,'UserData',app);
    runAnalysisNow([], [], fig);
catch ME
    app.logger.logError('块数输入回调错误', ME.message);
end
end

% =========================================================================
%  主分析函数
% =========================================================================
function runAnalysisNow(~, ~, fig)
if ~ishandle(fig), return; end
app = get(fig,'UserData');
if app.isRunning, return; end
app.isRunning = true;
set(fig,'UserData',app);
try
    if ~app.imageLoaded
        set(app.ui.resultText,'String',{'请先加载图像。'});
        app.isRunning = false; set(fig,'UserData',app); return;
    end

    nH = round(get(app.ui.heightBlocksSlider,'Value'));
    nW = round(get(app.ui.widthBlocksSlider, 'Value'));
    set(app.ui.heightBlocksValue,'String',num2str(nH));
    set(app.ui.widthBlocksValue, 'String',num2str(nW));

    [height, width] = size(app.originalImage);
    blockLength = ceil(height / nH);
    blockWidth  = ceil(width  / nW);
    app.blockSize = [blockLength, blockWidth];

    blockChanged = (nH ~= app.lastNH) || (nW ~= app.lastNW);
    if blockChanged
        densityMatrix = calculateDensity(app.originalImage, blockLength, blockWidth);
        if isempty(densityMatrix)
            set(app.ui.resultText,'String',{'密度矩阵为空，无法生成热力图'});
            app.isRunning = false; set(fig,'UserData',app); return;
        end
        app.densityMatrix = densityMatrix;
        app.lastNH = nH; app.lastNW = nW;
        app.logger.info('密度矩阵计算完成', sprintf('块数:%dx%d',nH,nW));
    end

    imgHash = numel(app.originalImage);
    if app.analysisImageHash ~= imgHash
        [app.bestBlockSize, app.detailBlockSize, app.densityChangeBlockSize] = ...
            analyzeBestBlockSize(app.originalImage);
        app.analysisImageHash = imgHash;
    end

    colormapNames = {'parula','jet','hot','cool','gray'};
    cmName = colormapNames{get(app.ui.colormapDropdown,'Value')};
    nL     = round(get(app.ui.contourSlider,'Value'));

    if blockChanged
        updateBlockPreview(app.originalImage, app.ui.blockAxes, blockLength, blockWidth, nH, nW);
    end

    updateContourPlot(app.densityMatrix, app.ui.contourAxes, cmName, ...
        blockLength, blockWidth, [height,width], nL);

    targetSize   = [min(height,400), min(width,400)];
    smoothFactor = get(app.ui.smoothFactor,'Value');
    interpMatrix = interpolateDensityMatrix(app.densityMatrix, targetSize, smoothFactor);
    updateContourPlot(interpMatrix, app.ui.interpolatedAxes, cmName, 1, 1, targetSize, nL);

    stats = calculateStatistics(app.densityMatrix);
    resultStr = {...
        sprintf('当前分析结果：'),...
        sprintf('分块数量：%d (%dx%d)', nH*nW, nH, nW),...
        sprintf('块大小：%dx%d px', blockLength, blockWidth),...
        sprintf('密度统计：'),...
        sprintf('  均值：%.4f', stats.mean),...
        sprintf('  标准差：%.4f', stats.std),...
        sprintf('  最小值：%.4f', stats.min),...
        sprintf('  最大值：%.4f', stats.max),...
        sprintf('  信息熵：%.4f', stats.entropy),...
        sprintf('推荐最佳块数：%dx%d', app.bestBlockSize(1), app.bestBlockSize(2)),...
        sprintf('详细分布推荐：%dx%d', app.detailBlockSize(1), app.detailBlockSize(2)),...
        sprintf('密度变化推荐：%dx%d', app.densityChangeBlockSize(1), app.densityChangeBlockSize(2))};
    set(app.ui.resultText,'String',resultStr);
    app.isRunning = false; set(fig,'UserData',app);

catch ME
    set(app.ui.resultText,'String',{sprintf('错误：'), ME.message});
    app.logger.logError('分析错误', ME.message);
    app.isRunning = false; set(fig,'UserData',app);
end
end

% =========================================================================
%  核心计算函数
% =========================================================================
function densityMatrix = calculateDensity(img, blockLength, blockWidth)
% FIX: 修正 reshape/permute 维度顺序，确保每个块平均连续像素
if isempty(img) || blockLength <= 0 || blockWidth <= 0
    densityMatrix = []; return;
end
[height, width] = size(img);
nH = ceil(height / blockLength);
nW = ceil(width  / blockWidth);
if nH == 0 || nW == 0, densityMatrix = []; return; end

% 零填充使尺寸整除
padH   = nH * blockLength - height;
padW   = nW * blockWidth  - width;
imgPad = padarray(double(img), [padH, padW], 0, 'post');

% FIX: 正确的 reshape + permute
% imgPad 尺寸: [nH*blockLength, nW*blockWidth]
% reshape 为:  [blockLength, nH, blockWidth, nW]
% permute 为:  [blockLength, blockWidth, nH, nW]  -> 按块内像素排列
blocked = reshape(imgPad, blockLength, nH, blockWidth, nW);
blocked = permute(blocked, [1 3 2 4]);   % [blockLength, blockWidth, nH, nW]
densityMatrix = squeeze(mean(mean(blocked, 1), 2));  % [nH, nW]
end

% -------------------------------------------------------------------------
function [bestNumBlocks, detailNumBlocks, densityChangeNumBlocks] = analyzeBestBlockSize(img)
[height, width] = size(img);
minBlocks  = 5;
maxBlocksH = max(minBlocks, min(200, floor(height/5)));
maxBlocksW = max(minBlocks, min(100, floor(width /5)));

candidatesH = unique(round(linspace(minBlocks, maxBlocksH, 15)));
candidatesW = unique(round(linspace(minBlocks, maxBlocksW, 15)));

scoresH       = zeros(length(candidatesH),1);
detailScoresH = zeros(length(candidatesH),1);
dcScoresH     = zeros(length(candidatesH),1);
for i = 1:length(candidatesH)
    nH = candidatesH(i);
    nW = max(1, round(nH * width / height));
    dm = calculateDensity(img, ceil(height/nH), ceil(width/nW));
    if ~isempty(dm)
        scoresH(i)       = evaluateBlockSize(dm, ceil(height/nH), size(img));
        detailScoresH(i) = calculateDetailScore(dm);
        dcScoresH(i)     = calculateDensityChangeScore(dm);
    end
end

scoresW = zeros(length(candidatesW),1);
for i = 1:length(candidatesW)
    nW = candidatesW(i);
    nH = max(1, round(nW * height / width));
    dm = calculateDensity(img, ceil(height/nH), ceil(width/nW));
    if ~isempty(dm)
        scoresW(i) = evaluateBlockSize(dm, ceil(width/nW), size(img));
    end
end

[~,idxH]      = max(scoresH);
[~,idxW]      = max(scoresW);
[~,idxDetail] = max(detailScoresH);
[~,idxDC]     = max(dcScoresH);

bestNumBlocks          = [candidatesH(idxH),      candidatesW(idxW)];
detailNumBlocks        = [candidatesH(idxDetail),  max(1,round(candidatesH(idxDetail)*width/height))];
densityChangeNumBlocks = [candidatesH(idxDC),      max(1,round(candidatesH(idxDC)*width/height))];
end

% -------------------------------------------------------------------------
function score = evaluateBlockSize(densityMatrix, blockSize, imageSize)
if isempty(densityMatrix), score = 0; return; end
entropyVal   = calculateEntropy(densityMatrix);
variance     = var(densityMatrix(:));
[numH, numW] = size(densityMatrix);
totalBlocks  = numH * numW;
h = imageSize(1); w = imageSize(2);
idealMin = max(10,  floor(sqrt(h*w)/50));
idealMax = min(1000, ceil(sqrt(h*w)/10));
if totalBlocks >= idealMin && totalBlocks <= idealMax
    blockCountScore = 1.0;
else
    mid = (idealMin + idealMax)/2;
    rng = max(1,(idealMax - idealMin)/2);
    blockCountScore = max(0, 1.0 - abs(totalBlocks - mid)/rng);
end
minBS = 5; maxBS = min(ceil(max(h,w)/10),200);
mid   = (minBS + maxBS)/2;
rng   = max(1,(maxBS - minBS)/2);
blockSizeScore     = max(0, 1.0 - abs(blockSize - mid)/rng);
detailScore        = calculateDetailScore(densityMatrix);
densityChangeScore = calculateDensityChangeScore(densityMatrix);
score = 0.25*entropyVal + 0.20*variance + 0.15*blockCountScore + ...
        0.10*blockSizeScore + 0.20*detailScore + 0.10*densityChangeScore;
end

function detailScore = calculateDetailScore(densityMatrix)
if size(densityMatrix,1) < 2 || size(densityMatrix,2) < 2
    detailScore = 0.5; return;
end
[gx,gy] = gradient(densityMatrix);
mag = sqrt(gx.^2 + gy.^2);
mn  = mean(mag(:)); sd = std(mag(:));
if mn == 0, detailScore = 0; return; end
detailScore = min(1.0, mn/(mn+0.1)) * max(0.5, 1.0 - sd/(mn+0.1));
end

function densityChangeScore = calculateDensityChangeScore(densityMatrix)
if size(densityMatrix,1) < 2 || size(densityMatrix,2) < 2
    densityChangeScore = 0.5; return;
end
hDiff    = abs(densityMatrix(:,2:end) - densityMatrix(:,1:end-1));
vDiff    = abs(densityMatrix(2:end,:) - densityMatrix(1:end-1,:));
meanDiff = (mean(hDiff(:)) + mean(vDiff(:)))/2;
if meanDiff == 0, densityChangeScore = 0;
else,             densityChangeScore = min(1.0, meanDiff/(meanDiff+0.1));
end
end

function entropy = calculateEntropy(densityMatrix)
vals = densityMatrix(:);
vals = vals(~isnan(vals));
if isempty(vals), entropy = 0; return; end
numBins = max(10, min(50, numel(vals)));
counts  = histcounts(vals, numBins);
counts  = counts(counts > 0);
prob    = counts / sum(counts);
entropy = -sum(prob .* log2(prob));
end

% =========================================================================
%  插值平滑
% =========================================================================
function interpolatedMatrix = interpolateDensityMatrix(densityMatrix, targetSize, smoothFactor)
if nargin < 3 || isempty(smoothFactor), smoothFactor = 0.8; end
try
    [h, w] = size(densityMatrix);
    if isempty(densityMatrix), interpolatedMatrix = []; return; end
    [x,y]   = meshgrid(1:w, 1:h);
    [xi,yi] = meshgrid(linspace(1,w,targetSize(2)), linspace(1,h,targetSize(1)));
    interpolatedMatrix = interp2(x, y, densityMatrix, xi, yi, 'cubic');
    interpolatedMatrix(isnan(interpolatedMatrix)) = 0;
    scaleH = targetSize(1)/h; scaleW = targetSize(2)/w;
    sigma  = max(1.0, min(mean([scaleH,scaleW])*smoothFactor, 8.0));
    gaussKernelSize = 2*ceil(3*sigma)+1;
    gaussFilter = fspecial('gaussian', gaussKernelSize, sigma);
    interpolatedMatrix = imfilter(interpolatedMatrix, gaussFilter, 'replicate');
    interpolatedMatrix = max(0, min(1, interpolatedMatrix));
catch ME
    warning('插值平滑失败: %s', ME.message);
    interpolatedMatrix = densityMatrix;
end
end

% =========================================================================
%  可视化
% =========================================================================
function updateBlockPreview(img, ax, blockLength, blockWidth, nH, nW)
try
    [h,w]      = size(img);
    previewImg = double(img);
    previewImg(1:blockLength:h, :) = 0.5;
    previewImg(:, 1:blockWidth:w)  = 0.5;
    imshow(previewImg, [0 1], 'Parent', ax);
    title(ax, sprintf('切块预览  %d(高) × %d(宽) 块\n每块 %d×%d px', nH, nW, blockLength, blockWidth));
catch ME
    warning('更新切块预览失败: %s', ME.message);
end
end

function updateContourPlot(densityMatrix, ax, colormapName, blockLength, blockWidth, imageSize, nL)
try
    cla(ax);
    if isempty(densityMatrix) || length(imageSize) < 2, return; end
    height = imageSize(1); width = imageSize(2);
    isSmoothed = (blockLength == 1 && blockWidth == 1);
    if isSmoothed
        displayMatrix = densityMatrix;
    else
        displayMatrix = kron(densityMatrix, ones(blockLength, blockWidth));
        displayMatrix = displayMatrix(1:height, 1:width);
    end
    imagesc(ax, displayMatrix);
    colormap(ax, colormapName); colorbar(ax);
    hold(ax,'on');
    if max(displayMatrix(:)) > min(displayMatrix(:))
        if isSmoothed
            contour(ax, displayMatrix, nL, 'w', 'LineWidth',0.8);
        else
            contour(ax, displayMatrix, nL, 'k', 'LineWidth',0.5);
        end
    end
    hold(ax,'off');
    if isSmoothed
        title(ax, sprintf('平滑等值线图  （%d 条等值线）', nL));
    else
        title(ax, sprintf('密度等值线图  （%d 条等值线）', nL));
    end
    axis(ax,'tight'); drawnow limitrate;
catch ME
    warning('更新等值线图失败: %s', ME.message);
end
end

% =========================================================================
%  保存功能
% =========================================================================
function saveResultsCallback(~, ~, fig)
app = get(fig,'UserData');
if ~app.imageLoaded
    set(app.ui.resultText,'String',{'请先加载图像。'}); return;
end
try
    saveDir = uigetdir(pwd, '选择保存目录');
    if isequal(saveDir,0), return; end
    baseName  = ['density_analysis_' nowStr()];
    choices   = {'全部图像和数据','仅图像','仅数据','自定义选择'};
    [choiceIdx,ok] = listdlg('ListString',choices,'SelectionMode','single',...
        'Name','保存选项','PromptString','请选择要保存的内容:',...
        'InitialValue',1,'ListSize',[300 150]);
    if ~ok, return; end
    savedItems = {};
    switch choiceIdx
        case 1
            savedItems = [saveAllImages(app,saveDir,baseName), ...
                          saveAllData(app,saveDir,baseName), ...
                          saveReport(app,saveDir,baseName)];
        case 2, savedItems = saveAllImages(app,saveDir,baseName);
        case 3, savedItems = [saveAllData(app,saveDir,baseName), saveReport(app,saveDir,baseName)];
        case 4, savedItems = customSave(app,saveDir,baseName);
    end
    if isempty(savedItems)
        set(app.ui.resultText,'String',{'未选择保存内容。'});
    else
        resultStr = [{sprintf('保存成功')},{sprintf('目录：%s',saveDir)},{sprintf('包含：')}];
        for i = 1:length(savedItems)
            resultStr{end+1} = sprintf('  • %s', savedItems{i}); %#ok<AGROW>
        end
        set(app.ui.resultText,'String',resultStr);
        app.logger.info('保存成功',sprintf('保存了%d个项目',length(savedItems)));
    end
catch ME
    set(app.ui.resultText,'String',{sprintf('保存失败：'), ME.message});
    app.logger.logError('保存失败',ME.message);
end
end

function savedItems = saveAllImages(app, saveDir, baseName)
savedItems = {};
colormapNames = {'parula','jet','hot','cool','gray'};
cmName = colormapNames{get(app.ui.colormapDropdown,'Value')};
try, imwrite(app.originalImage, fullfile(saveDir,[baseName '_original.png']));
     savedItems{end+1} = '原始图像'; catch ME
     app.logger.logWarning('保存原始图像失败',ME.message); end
try, saveAxesImage(app.ui.blockAxes,        fullfile(saveDir,[baseName '_preview.png']),  cmName);
     savedItems{end+1} = '切块预览图'; catch ME
     app.logger.logWarning('保存切块预览失败',ME.message); end
try, saveAxesImage(app.ui.contourAxes,      fullfile(saveDir,[baseName '_contour.png']),  cmName);
     savedItems{end+1} = '密度等值线图'; catch ME
     app.logger.logWarning('保存密度等值线图失败',ME.message); end
try, saveAxesImage(app.ui.interpolatedAxes, fullfile(saveDir,[baseName '_smooth.png']),   cmName);
     savedItems{end+1} = '平滑等值线图'; catch ME
     app.logger.logWarning('保存平滑等值线图失败',ME.message); end
end

function savedItems = saveAllData(app, saveDir, baseName)
savedItems = {};
try
    exportData.version              = app.version;
    exportData.timestamp            = nowStr();
    exportData.imageSize            = size(app.originalImage);
    exportData.densityMatrix        = app.densityMatrix;
    exportData.blockSize            = app.blockSize;
    exportData.blockCount           = [app.lastNH, app.lastNW];
    exportData.stats                = calculateStatistics(app.densityMatrix);
    exportData.bestBlockSize        = app.bestBlockSize;
    exportData.detailBlockSize      = app.detailBlockSize;
    exportData.densityChangeBlockSize = app.densityChangeBlockSize;
    save(fullfile(saveDir,[baseName '_data.mat']),'exportData','-v7.3');
    savedItems{end+1} = 'MAT数据文件';
catch ME, app.logger.logWarning('保存MAT数据失败',ME.message); end
try
    % FIX: 替换废弃的 csvwrite
    writematrix(app.densityMatrix, fullfile(saveDir,[baseName '_density.csv']));
    savedItems{end+1} = 'CSV数据文件';
catch ME, app.logger.logWarning('保存CSV数据失败',ME.message); end
try
    stats = calculateStatistics(app.densityMatrix);
    fid   = fopen(fullfile(saveDir,[baseName '_stats.txt']),'w','n','UTF-8');
    if fid ~= -1
        fprintf(fid,'密度分布统计信息\n==================\n\n');
        fprintf(fid,'生成时间: %s\n', nowStr());
        fprintf(fid,'图像尺寸: %d x %d\n', size(app.originalImage,1), size(app.originalImage,2));
        fprintf(fid,'块数: %d x %d\n块大小: %d x %d\n\n', ...
            app.lastNH, app.lastNW, app.blockSize(1), app.blockSize(2));
        fprintf(fid,'均值: %.6f\n标准差: %.6f\n最小值: %.6f\n最大值: %.6f\n', ...
            stats.mean, stats.std, stats.min, stats.max);
        fprintf(fid,'信息熵: %.6f\n偏度: %.6f\n峰度: %.6f\n', ...
            stats.entropy, stats.skewness, stats.kurtosis);
        fclose(fid);
        savedItems{end+1} = '统计信息文本';
    end
catch ME, app.logger.logWarning('保存统计信息失败',ME.message); end
end

function savedItems = saveReport(app, saveDir, baseName)
savedItems = {};
try
    generateTextReport(app, fullfile(saveDir,[baseName '_report.txt']));
    savedItems{end+1} = '分析报告(TXT)';
catch ME, app.logger.logWarning('生成文本报告失败',ME.message); end
try
    generateHTMLReport(app, fullfile(saveDir,[baseName '_report.html']));
    savedItems{end+1} = '分析报告(HTML)';
catch ME, app.logger.logWarning('生成HTML报告失败',ME.message); end
end

function savedItems = customSave(app, saveDir, baseName)
savedItems = {};
d     = uifigure('Name','自定义保存','Position',[500 400 300 400]);
items = {'原始图像','切块预览图','密度等值线图','平滑等值线图',...
         'MAT数据文件','CSV数据文件','统计信息文本','分析报告(TXT)','分析报告(HTML)'};
cbs   = gobjects(length(items),1);
for i = 1:length(items)
    cbs(i) = uicheckbox(d,'Position',[30 360-30*i 250 25],'Text',items{i},'Value',true);
end
uibutton(d,'Position',[50 30 80 30],'Text','保存','ButtonPushedFcn',@(~,~) doSave());
uibutton(d,'Position',[160 30 80 30],'Text','取消','ButtonPushedFcn',@(~,~) delete(d));
uiwait(d);

    function doSave()
        colormapNames = {'parula','jet','hot','cool','gray'};
        cmName = colormapNames{get(app.ui.colormapDropdown,'Value')};
        if cbs(1).Value, try, imwrite(app.originalImage, fullfile(saveDir,[baseName '_original.png']));
            savedItems{end+1}='原始图像'; catch, end; end
        if cbs(2).Value, try, saveAxesImage(app.ui.blockAxes,        fullfile(saveDir,[baseName '_preview.png']),  cmName);
            savedItems{end+1}='切块预览图'; catch, end; end
        if cbs(3).Value, try, saveAxesImage(app.ui.contourAxes,      fullfile(saveDir,[baseName '_contour.png']),  cmName);
            savedItems{end+1}='密度等值线图'; catch, end; end
        if cbs(4).Value, try, saveAxesImage(app.ui.interpolatedAxes, fullfile(saveDir,[baseName '_smooth.png']),   cmName);
            savedItems{end+1}='平滑等值线图'; catch, end; end
        if cbs(5).Value, try
            ed.densityMatrix=app.densityMatrix; ed.blockSize=app.blockSize;
            ed.stats=calculateStatistics(app.densityMatrix);
            save(fullfile(saveDir,[baseName '_data.mat']),'ed','-v7.3');
            savedItems{end+1}='MAT数据文件'; catch, end; end
        if cbs(6).Value, try
            writematrix(app.densityMatrix,fullfile(saveDir,[baseName '_density.csv']));
            savedItems{end+1}='CSV数据文件'; catch, end; end
        if cbs(7).Value, try
            s=calculateStatistics(app.densityMatrix);
            fid=fopen(fullfile(saveDir,[baseName '_stats.txt']),'w','n','UTF-8');
            if fid~=-1
                fprintf(fid,'均值:%.6f\n标准差:%.6f\n最小:%.6f\n最大:%.6f\n',s.mean,s.std,s.min,s.max);
                fclose(fid); savedItems{end+1}='统计信息文本';
            end; catch, end; end
        if cbs(8).Value, try, generateTextReport(app,fullfile(saveDir,[baseName '_report.txt']));
            savedItems{end+1}='分析报告(TXT)'; catch, end; end
        if cbs(9).Value, try, generateHTMLReport(app,fullfile(saveDir,[baseName '_report.html']));
            savedItems{end+1}='分析报告(HTML)'; catch, end; end
        delete(d);
    end
end

function saveAxesImage(ax, filePath, colormapName)
try
    tmpFig = figure('Visible','off','Color','w','PaperPositionMode','auto');
    newAx  = copyobj(ax, tmpFig);
    set(newAx,'Position',[0.13 0.11 0.775 0.815]);
    colormap(newAx, colormapName); colorbar(newAx);
    [~,~,ext] = fileparts(filePath);
    switch lower(ext)
        case {'.png','.jpg','.jpeg','.tif','.bmp'}
            print(tmpFig, filePath, sprintf('-d%s',ext(2:end)), '-r300');
        otherwise
            print(tmpFig, filePath, '-dpng', '-r300');
    end
    close(tmpFig);
catch ME
    if exist('tmpFig','var') && ishandle(tmpFig), close(tmpFig); end
    rethrow(ME);
end
end

% =========================================================================
%  辅助函数
% =========================================================================
function merged = mergeStructs(default, custom)
merged = default;
fields = fieldnames(custom);
for i = 1:length(fields)
    f = fields{i};
    if isfield(default,f) && isstruct(default.(f)) && isstruct(custom.(f))
        merged.(f) = mergeStructs(default.(f), custom.(f));
    else
        merged.(f) = custom.(f);
    end
end
end

function s = nowStr()
% FIX: 替换废弃的 datestr(now) 
s = char(datetime('now','Format','yyyy-MM-dd_HH-mm-ss'));
end
