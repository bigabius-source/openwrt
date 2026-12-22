/* Sulfat UI translations. Russian remains the source language; English is the first-install default. */
(()=>{
'use strict';
const dict={
en:{
'УПРАВЛЕНИЕ':'CONTROL','УПРАВЛЕНИЕ':'CONTROL','Обзор':'Overview','Подключение':'Connection','DNS и маршруты':'DNS & Routes','Серверы':'Servers','Система и логи':'System & Logs','ПРИЛОЖЕНИЕ':'APP','Обновить Sulfat':'Update Sulfat','Удалить Sulfat':'Remove Sulfat','Сетевые настройки OpenWrt не затрагиваются.':'OpenWrt network settings are not changed.','Проверка состояния':'Checking status','Управление подключением':'Connection control','Состояние сети и быстрые действия.':'Network status and quick actions.','Подключить':'Connect','СОСТОЯНИЕ CORE':'CORE STATUS','Проверка':'Checking','Не запущен':'Not running','Ожидание запуска':'Waiting to start','Процесс':'Process','Режим работы':'Operating mode','Локальный прокси':'Local proxy','Подписки и подключение':'Subscriptions & connection','Обновить статус':'Refresh status','МАРШРУТИЗАЦИЯ РОУТЕРА':'ROUTER ROUTING','Прозрачный режим':'Transparent mode','БЫСТРЫЙ ДОСТУП':'QUICK ACCESS','Основные разделы':'Main sections','Подписка и запуск':'Subscription & startup','Загрузи профиль, проверь его и запусти Hiddify Core.':'Load a profile, validate it, and start Hiddify Core.','Источник конфигурации':'Configuration source','Ссылка подписки или отдельная ссылка VLESS / VMess / Trojan.':'Subscription URL or a standalone VLESS / VMess / Trojan link.','Ссылка подписки или конфигурации':'Subscription or configuration URL','Сохранённые подписки':'Saved subscriptions','Можно хранить несколько источников':'Multiple sources can be stored','Загружаю список подписок…':'Loading subscriptions…','Сохранить ссылку':'Save link','Загрузить подписку и запустить Core':'Load subscription and start Core','Остановить Core':'Stop Core','DNS-серверы':'DNS servers','Личные правила':'Custom rules','Сохранить DNS и правила':'Save DNS & rules','Серверы и группы':'Servers & groups','Проверить задержку':'Test latency','Режим выбора сервера':'Server selection mode','Режим подключения':'Connection mode','Система':'System','Проверка и диагностика':'Checks & diagnostics','Проверить роутер':'Check router','Готовность роутера':'Router readiness','Журнал событий':'Event log','Скопировать диагностику':'Copy diagnostics','Обновить журнал и статус':'Refresh logs & status','Журнал пока пуст.':'The log is empty.','Язык':'Language','Английский':'English','Русский':'Russian','Персидский':'Persian','Китайский':'Chinese','Сохранение на роутере':'Saved on router','Язык интерфейса':'Interface language'
},
fa:{
'УПРАВЛЕНИЕ':'کنترل','Обзор':'نمای کلی','Подключение':'اتصال','DNS и маршруты':'DNS و مسیرها','Серверы':'سرورها','Система и логи':'سیستم و گزارش‌ها','ПРИЛОЖЕНИЕ':'برنامه','Обновить Sulfat':'به‌روزرسانی Sulfat','Удалить Sulfat':'حذف Sulfat','Сетевые настройки OpenWrt не затрагиваются.':'تنظیمات شبکه OpenWrt تغییر نمی‌کند.','Проверка состояния':'در حال بررسی وضعیت','Управление подключением':'مدیریت اتصال','Состояние сети и быстрые действия.':'وضعیت شبکه و اقدامات سریع.','Подключить':'اتصال','СОСТОЯНИЕ CORE':'وضعیت هسته','Проверка':'در حال بررسی','Не запущен':'اجرا نشده','Ожидание запуска':'در انتظار اجرا','Процесс':'فرایند','Режим работы':'حالت عملکرد','Локальный прокси':'پروکسی محلی','Подписки и подключение':'اشتراک‌ها و اتصال','Обновить статус':'به‌روزرسانی وضعیت','МАРШРУТИЗАЦИЯ РОУТЕРА':'مسیریابی روتر','Прозрачный режим':'حالت شفاف','БЫСТРЫЙ ДОСТУП':'دسترسی سریع','Основные разделы':'بخش‌های اصلی','Подписка и запуск':'اشتراک و راه‌اندازی','Источник конфигурации':'منبع پیکربندی','Сохранённые подписки':'اشتراک‌های ذخیره‌شده','Сохранить ссылку':'ذخیره پیوند','Загрузить подписку и запустить Core':'بارگیری اشتراک و اجرای هسته','Остановить Core':'توقف هسته','DNS-серверы':'سرورهای DNS','Личные правила':'قوانین سفارشی','Сохранить DNS и правила':'ذخیره DNS و قوانین','Серверы и группы':'سرورها و گروه‌ها','Проверить задержку':'آزمایش تأخیر','Режим выбора сервера':'حالت انتخاب سرور','Режим подключения':'حالت اتصال','Система':'سیستم','Проверка и диагностика':'بررسی و عیب‌یابی','Проверить роутер':'بررسی روتر','Готовность роутера':'آمادگی روتر','Журнал событий':'گزارش رویدادها','Скопировать диагностику':'کپی اطلاعات عیب‌یابی','Обновить журнал и статус':'به‌روزرسانی گزارش و وضعیت','Журнал пока пуст.':'گزارش هنوز خالی است.','Язык':'زبان','Английский':'English','Русский':'Русский','Персидский':'فارسی','Китайский':'中文','Сохранение на роутере':'ذخیره در روتر','Язык интерфейса':'زبان رابط'
},
zh:{
'УПРАВЛЕНИЕ':'控制面板','Обзор':'概览','Подключение':'连接','DNS и маршруты':'DNS 与路由','Серверы':'服务器','Система и логи':'系统与日志','ПРИЛОЖЕНИЕ':'应用','Обновить Sulfat':'更新 Sulfat','Удалить Sulfat':'卸载 Sulfat','Сетевые настройки OpenWrt не затрагиваются.':'不会更改 OpenWrt 网络设置。','Проверка состояния':'正在检查状态','Управление подключением':'连接管理','Состояние сети и быстрые действия.':'网络状态与快捷操作。','Подключить':'连接','СОСТОЯНИЕ CORE':'核心状态','Проверка':'检查中','Не запущен':'未运行','Ожидание запуска':'等待启动','Процесс':'进程','Режим работы':'运行模式','Локальный прокси':'本地代理','Подписки и подключение':'订阅与连接','Обновить статус':'刷新状态','МАРШРУТИЗАЦИЯ РОУТЕРА':'路由器流量路由','Прозрачный режим':'透明代理模式','БЫСТРЫЙ ДОСТУП':'快捷入口','Основные разделы':'主要功能','Подписка и запуск':'订阅与启动','Источник конфигурации':'配置来源','Сохранённые подписки':'已保存的订阅','Сохранить ссылку':'保存链接','Загрузить подписку и запустить Core':'加载订阅并启动核心','Остановить Core':'停止核心','DNS-серверы':'DNS 服务器','Личные правила':'自定义规则','Сохранить DNS и правила':'保存 DNS 与规则','Серверы и группы':'服务器与分组','Проверить задержку':'测试延迟','Режим выбора сервера':'服务器选择模式','Режим подключения':'连接模式','Система':'系统','Проверка и диагностика':'检查与诊断','Проверить роутер':'检查路由器','Готовность роутера':'路由器状态','Журнал событий':'事件日志','Скопировать диагностику':'复制诊断信息','Обновить журнал и статус':'刷新日志与状态','Журнал пока пуст.':'日志为空。','Язык':'语言','Английский':'English','Русский':'Русский','Персидский':'波斯语','Китайский':'中文','Сохранение на роутере':'保存在路由器','Язык интерфейса':'界面语言'
}};
const names={en:'English',ru:'Русский',fa:'فارسی',zh:'中文'};
let lang='en';
const translate=s=>dict[lang]?.[s]||s;
function walk(root){
 const w=document.createTreeWalker(root,NodeFilter.SHOW_TEXT);
 const nodes=[];while(w.nextNode())nodes.push(w.currentNode);
 for(const n of nodes){const raw=n.nodeValue;if(raw&&raw.trim()){const lead=raw.match(/^\s*/)[0],tail=raw.match(/\s*$/)[0],key=raw.trim();if(translate(key)!==key)n.nodeValue=lead+translate(key)+tail;}}
 root.querySelectorAll('[placeholder],[aria-label],[title]').forEach(el=>['placeholder','aria-label','title'].forEach(a=>{const v=el.getAttribute(a);if(v&&translate(v)!==v)el.setAttribute(a,translate(v));}));
}
function apply(){
 document.documentElement.lang=lang==='fa'?'fa':lang==='zh'?'zh-CN':lang;
 document.documentElement.dir=lang==='fa'?'rtl':'ltr';
 document.body.classList.toggle('rtl',lang==='fa');
 walk(document.body);
 const sel=document.getElementById('languageSelect');if(sel)sel.value=lang;
}
async function load(){
 try{const r=await fetch('/cgi-bin/language',{cache:'no-store'});const j=await r.json();if(names[j.language])lang=j.language;}catch(_){}
 apply();
}
document.addEventListener('change',async e=>{
 if(e.target?.id!=='languageSelect')return;
 const next=e.target.value;if(!names[next])return;
 e.target.disabled=true;
 try{const r=await fetch('/cgi-bin/language',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({language:next})});const j=await r.json();if(!r.ok||j.error)throw new Error(j.error||'save failed');lang=next;location.reload();}
 catch(_){e.target.value=lang;alert('Could not save language setting.');}
 finally{e.target.disabled=false;}
});
const observer=new MutationObserver(records=>{for(const rec of records){if(rec.type==='childList')rec.addedNodes.forEach(n=>{if(n.nodeType===Node.TEXT_NODE){const k=n.nodeValue?.trim();if(k&&translate(k)!==k)n.nodeValue=n.nodeValue.replace(k,translate(k));}else if(n.nodeType===Node.ELEMENT_NODE)walk(n);});else if(rec.type==='characterData'){const k=rec.target.nodeValue?.trim();if(k&&translate(k)!==k)rec.target.nodeValue=rec.target.nodeValue.replace(k,translate(k));}}});
document.addEventListener('DOMContentLoaded',()=>{load();observer.observe(document.body,{subtree:true,childList:true,characterData:true});});
})();