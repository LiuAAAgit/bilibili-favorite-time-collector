# bilibili-favorite-time-collector
B站收藏夹时长统计助手

打开firefox，打开油猴，新建一个用户脚本。

把monkey-script.s的代码复制进去，save。

把你的收藏夹分享到动态

使用firefox访问这个收藏夹页面，url例如：https://www.bilibili.com/medialist/detail/XXXXXXX，只有这类url才能自动触发脚本按钮。

点击脚本按钮，输入收藏夹id、sessdata

收藏夹id：从你的空间进入收藏夹，找到url中fid=后面的数字，就是id。

sessdata：登录账号后，在b站页面，F12-应用程序-cookie-bilibili.com-SESSDATA，复制值。

即可。
