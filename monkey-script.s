// ==UserScript==
// @name         B站收藏夹视频时长统计（AI版）
// @namespace    http://tampermonkey.net/
// @version      2.3
// @description  手动输入收藏夹ID，自动翻页统计总时长（修复Ps参数超限+仅获取39条问题）
// @author       优化版
// @match        https://www.bilibili.com/medialist/detail/*
// @match        https://www.bilibili.com/medialist/collect*
// @icon         https://www.bilibili.com/favicon.ico
// @grant        GM_notification
// @grant        GM_xmlhttpRequest
// ==/UserScript==

(function() {
    'use strict';

    // 配置项 - 核心修复：Ps参数改为39（B站API上限）
    const CONFIG = {
        pageSize: 39,          // B站收藏夹API Ps参数最大支持39，超过会触发字段验证错误
        maxPages: 100,         // 最大翻页数（防止无限循环）
        requestDelay: 500,     // 延迟500ms，避免触发API限流
        timeout: 15000
    };

    // 加载状态管理
    const loadingManager = {
        show: function(message) {
            let div = document.getElementById('tm-loading-indicator');
            if (!div) {
                div = document.createElement('div');
                div.id = 'tm-loading-indicator';
                div.style.cssText = `
                    position: fixed;
                    top: 50%;
                    left: 50%;
                    transform: translate(-50%, -50%);
                    background-color: rgba(0,0,0,0.9);
                    color: white;
                    padding: 25px;
                    border-radius: 12px;
                    z-index: 10000;
                    text-align: center;
                    font-size: 14px;
                    min-width: 280px;
                    border: 2px solid #00a1d6;
                    box-shadow: 0 4px 25px rgba(0,0,0,0.4);
                    font-family: system-ui, -apple-system, sans-serif;
                `;
                document.body.appendChild(div);
            }
            div.innerHTML = `
                <div style="margin-bottom:12px;font-weight:bold;font-size:16px;">${message}</div>
                <div style="margin-bottom:15px;color:#ccc;font-size:13px;">请耐心等待，正在自动翻页统计中...</div>
                <div id="tm-loading-progress" style="color:#00a1d6;font-size:13px;line-height:1.5;"></div>
                <div id="tm-loading-details" style="color:#888;font-size:12px;margin-top:8px;"></div>
            `;
            div.style.display = 'block';
        },

        updateProgress: function(currentPage, totalVideos, totalSeconds, hasMore, totalPages) {
            const progressDiv = document.getElementById('tm-loading-progress');
            const detailsDiv = document.getElementById('tm-loading-details');
            if (progressDiv && detailsDiv) {
                const hours = Math.floor(totalSeconds / 3600);
                const minutes = Math.floor((totalSeconds % 3600) / 60);
                const seconds = totalSeconds % 60;

                // 优化进度显示：增加总页数提示
                const pageInfo = totalPages ? `/${totalPages}页` : '';
                progressDiv.innerHTML = `📊 进度: 第 ${currentPage}${pageInfo} | 已统计 ${totalVideos} 个视频`;
                detailsDiv.innerHTML = `⏱️ 当前时长: ${hours}小时${minutes}分钟${seconds}秒 | ${hasMore ? '正在继续翻页...' : '最后一页'}`;
            }
        },

        hide: function() {
            const div = document.getElementById('tm-loading-indicator');
            if (div) div.style.display = 'none';
        }
    };

    // 延迟函数
    function delay(ms) {
        return new Promise(resolve => setTimeout(resolve, ms));
    }

    async function getFavListDuration() {
        try {
            // 直接提示用户输入收藏夹ID
            const mediaId = prompt('请输入您的B站收藏夹ID（纯数字）:', '');
            if (!mediaId) return;

            // 基础格式验证（纯数字）
            if (!/^\d+$/.test(mediaId)) {
                alert('收藏夹ID格式不正确！请确认您输入的是纯数字ID。');
                return;
            }

            const SESSDATA = prompt('请输入您的SESSDATA（从浏览器Cookie中获取）:', '');
            if (!SESSDATA) return;

            // 开始统计
            await executeDurationCalculation(mediaId, SESSDATA);
        } catch (error) {
            loadingManager.hide();
            handleError(error);
        }
    }

    async function executeDurationCalculation(mediaId, SESSDATA) {
        let totalSeconds = 0;
        let videoCount = 0;
        let currentPage = 1;
        let hasMore = true;
        let allVideos = [];
        let totalPages = 0; // 总页数

        try {
            loadingManager.show('正在初始化收藏夹统计...');

            // 主循环：自动翻页获取所有视频
            while (hasMore && currentPage <= CONFIG.maxPages) {
                loadingManager.updateProgress(currentPage, videoCount, totalSeconds, hasMore, totalPages);

                const data = await fetchFavList(mediaId, SESSDATA, currentPage, CONFIG.pageSize);

                if (!data || !data.medias) {
                    throw new Error(`第 ${currentPage} 页数据获取失败，请检查网络连接和参数`);
                }

                // 首次请求时获取总页数（优化体验）
                if (currentPage === 1 && data.pageinfo) {
                    totalPages = Math.ceil(data.pageinfo.total / CONFIG.pageSize);
                }

                // 处理当前页的视频数据
                let pageVideoCount = 0;
                data.medias.forEach(item => {
                    if (item.duration) {
                        totalSeconds += item.duration;
                        videoCount++;
                        pageVideoCount++;
                        allVideos.push({
                            title: item.title || '未知标题',
                            duration: item.duration,
                            bvid: item.bvid || '未知BV号',
                            page: currentPage
                        });
                    }
                });

                console.log(`第 ${currentPage} 页统计完成: ${pageVideoCount} 个视频`);

                // 仅依赖API返回的has_more判断是否有下一页
                hasMore = data.has_more && data.medias.length > 0;
                currentPage++;

                // 安全限制
                if (currentPage > CONFIG.maxPages) {
                    console.warn(`⚠️ 已达到安全限制的最大页数 ${CONFIG.maxPages}`);
                    hasMore = false;
                    break;
                }

                // 添加延迟，降低限流风险
                if (hasMore) {
                    await delay(CONFIG.requestDelay);
                }
            }

            loadingManager.hide();
            showCompleteResult(totalSeconds, videoCount, allVideos, totalPages || (currentPage - 1));
        } catch (error) {
            loadingManager.hide();
            handleError(error);
        }
    }

    async function fetchFavList(mediaId, SESSDATA, page, pageSize) {
        return new Promise((resolve, reject) => {
            const timeoutId = setTimeout(() => {
                reject(new Error(`请求第 ${page} 页超时（${CONFIG.timeout/1000}秒）`));
            }, CONFIG.timeout);

            // 构造请求参数（Ps=39，符合API限制）
            const params = new URLSearchParams({
                media_id: mediaId,
                pn: page.toString(),
                ps: pageSize.toString(), // 现在是39，不会触发max验证错误
                platform: 'web',
                order: 'mtime'
            });

            const apiUrl = `https://api.bilibili.com/x/v3/fav/resource/list?${params.toString()}`;

            console.log(`正在请求第 ${page} 页: ${apiUrl}`);

            GM_xmlhttpRequest({
                method: 'GET',
                url: apiUrl,
                headers: {
                    'Cookie': `SESSDATA=${encodeURIComponent(SESSDATA)};`,
                    'Referer': 'https://www.bilibili.com/',
                    'Accept': 'application/json, text/plain, */*',
                    'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
                },
                onload: function(response) {
                    clearTimeout(timeoutId);
                    try {
                        const data = JSON.parse(response.responseText);

                        if (data.code === 0) {
                            if (data.data && data.data.medias) {
                                resolve(data.data);
                            } else {
                                reject(new Error(`第 ${page} 页数据格式异常`));
                            }
                        } else {
                            const errorMsg = data.message || `API错误码: ${data.code}`;
                            if (data.code === -404) {
                                reject(new Error('收藏夹不存在或无权访问'));
                            } else if (data.code === -101) {
                                reject(new Error('账号未登录或SESSDATA已失效'));
                            } else if (data.code === 400) {
                                reject(new Error(`请求参数错误: ${errorMsg}（Ps参数上限为39）`));
                            } else {
                                reject(new Error(errorMsg));
                            }
                        }
                    } catch (error) {
                        reject(new Error('响应数据解析失败: ' + error.message));
                    }
                },
                onerror: function(error) {
                    clearTimeout(timeoutId);
                    reject(new Error(`网络请求失败: ${error.statusText || '未知错误'}`));
                },
                ontimeout: function() {
                    reject(new Error(`请求超时，可能是网络问题或B站API限制`));
                }
            });
        });
    }

    function showCompleteResult(totalSeconds, videoCount, allVideos, totalPages) {
        const hours = Math.floor(totalSeconds / 3600);
        const minutes = Math.floor((totalSeconds % 3600) / 60);
        const seconds = totalSeconds % 60;

        const avgDuration = videoCount > 0 ? Math.round(totalSeconds / videoCount) : 0;
        const avgMinutes = Math.floor(avgDuration / 60);
        const avgSeconds = avgDuration % 60;

        const resultDetails = `
🎉 收藏夹统计完成！

📊 基本统计：
• 视频数量：${videoCount.toLocaleString()} 个
• 遍历页数：${totalPages} 页
• 总时长：${hours} 小时 ${minutes} 分钟 ${seconds} 秒
• 平均时长：${avgMinutes} 分 ${avgSeconds} 秒

📈 数据详情：
• 总秒数：${totalSeconds.toLocaleString()} 秒
• 约合：${(hours / 24).toFixed(1)} 天
        `.trim();

        GM_notification({
            title: '🎊 统计完成！',
            text: `${videoCount}个视频，${hours}小时${minutes}分钟`,
            timeout: 12000
        });

        alert(resultDetails);

        console.group('📊 B站收藏夹详细统计结果');
        console.log(`视频数量: ${videoCount} 个`);
        console.log(`总页数: ${totalPages} 页`);
        console.log(`总时长: ${hours}小时${minutes}分钟${seconds}秒`);
        console.groupEnd();
    }

    function handleError(error) {
        let userMessage = error.message;

        if (error.message.includes('strconv.ParseInt')) {
            userMessage = '收藏夹ID格式错误，请确认使用纯数字ID';
        } else if (error.message.includes('未登录') || error.message.includes('SESSDATA')) {
            userMessage = '账号认证失败，请检查SESSDATA是否正确且未过期';
        } else if (error.message.includes('不存在') || error.message.includes('无权访问')) {
            userMessage = '收藏夹不存在或您无权访问此收藏夹';
        } else if (error.message.includes('Ps')) {
            userMessage = '请求参数错误：每页数量（Ps）超过B站API上限（39）';
        }

        GM_notification({
            title: '❌ 统计失败',
            text: userMessage.split('\n')[0],
            timeout: 10000
        });

        alert('❌ 统计失败\n\n' + userMessage);
        console.error('详细错误信息:', error);
    }

    // 添加界面按钮
    function addUIButton() {
        const existingBtn = document.getElementById('tm-duration-btn');
        if (existingBtn) existingBtn.remove();

        const btn = document.createElement('button');
        btn.id = 'tm-duration-btn';
        btn.innerHTML = '📊 统计收藏时长';
        btn.style.cssText = `
            position: fixed;
            bottom: 25px;
            right: 25px;
            z-index: 9999;
            padding: 14px 20px;
            background: linear-gradient(135deg, #00a1d6, #0086b3);
            color: white;
            border: none;
            border-radius: 10px;
            cursor: pointer;
            font-size: 15px;
            font-weight: bold;
            box-shadow: 0 4px 20px rgba(0,161,214,0.4);
            transition: all 0.3s ease;
            font-family: system-ui, -apple-system, sans-serif;
            min-width: 160px;
        `;

        btn.addEventListener('mouseenter', () => {
            btn.style.transform = 'translateY(-3px) scale(1.05)';
            btn.style.boxShadow = '0 8px 25px rgba(0,161,214,0.6)';
        });

        btn.addEventListener('mouseleave', () => {
            btn.style.transform = 'translateY(0) scale(1)';
            btn.style.boxShadow = '0 4px 20px rgba(0,161,214,0.4)';
        });

        btn.addEventListener('click', function() {
            btn.disabled = true;
            btn.innerHTML = '⏳ 统计中...';
            btn.style.opacity = '0.8';

            getFavListDuration().finally(() => {
                btn.disabled = false;
                btn.innerHTML = '📊 统计收藏时长';
                btn.style.opacity = '1';
            });
        });

        document.body.appendChild(btn);
    }

    // 页面加载完成后添加按钮
    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', addUIButton);
    } else {
        setTimeout(addUIButton, 1500);
    }

})();