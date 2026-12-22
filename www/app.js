const $=id=>document.getElementById(id);
function toast(s){const t=$('toast');t.textContent=s;t.classList.add('show');setTimeout(()=>t.classList.remove('show'),2800)}
function esc(s){return String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))}
async function api(action,body){const options={method:body===undefined?'GET':'POST',credentials:'same-origin'};if(body!==undefined){options.headers={'Content-Type':'application/json'};options.body=JSON.stringify(body)}const r=await fetch('/cgi-bin/api?action='+encodeURIComponent(action),options);const t=await r.text();let j;try{j=JSON.parse(t)}catch{throw new Error(t||'Некорректный ответ сервера')}if(!r.ok||j.error)throw new Error(j.error||'Ошибка запроса');return j}
function renderServers(data){
 const root=$('servers'),groups=data?.items||data?.Items||[];
 const isGroupType=it=>{const type=String(it.type||it.Type||'').toLowerCase(),tag=String(it.tag||it.Tag||'').toLowerCase();return ['selector','urltest','url-test','direct','block','dns'].includes(type)||['lowest','balance'].includes(tag)||(it.items||it.Items||[]).length>0};
 const selectorGroups=groups.filter(g=>String(g.tag||g.Tag||'').toLowerCase()==='select');
 const sourceGroups=selectorGroups.length?selectorGroups:groups.filter(g=>!['lowest','balance'].includes(String(g.tag||g.Tag||'').toLowerCase()));
 const visibleGroups=sourceGroups.map(g=>({...g,items:(g.items||g.Items||[]).filter(it=>it.isVisible!==false&&it.is_visible!==false&&!isGroupType(it))})).filter(g=>(g.items||[]).length);
 if(!visibleGroups.length){root.innerHTML='<p class="muted">Реальные серверы в сохранённой подписке пока не найдены.</p>';return}
 root.innerHTML=visibleGroups.map(g=>{
  const group=g.tag||g.Tag||'Группа',selected=g.selected||g.Selected||'',items=g.items||g.Items||[];
  const visible=items;
  return '<section class="server-group"><div class="server-group-head"><strong>'+esc(group)+'</strong><div><small>'+visible.length+' серверов</small> <button class="ghost" data-test-group="'+esc(group)+'">Пинг</button></div></div><div class="server-list">'+visible.map(it=>{
   const tag=it.tag||it.Tag||'',name=it.tagDisplay||it.tag_display||tag,delay=it.urlTestDelay??it.url_test_delay??0,active=selected?tag===selected:!!(it.isSelected||it.is_selected);
   const kind=it.latencyType||(it.urlTestDelay!==undefined?'Core':'TCP connect'),latency=delay>=65000?(kind==='нет TCP-инструмента'?'нет TCP-инструмента':'нет TCP'):(delay>0?kind+' '+Math.round(delay)+' мс':'—');
   return '<button class="server-option '+(active?'active':'')+'" data-group="'+esc(group)+'" data-outbound="'+esc(tag)+'"><span class="server-name">'+esc(name)+'</span><span class="server-meta">'+(active?'● ':'')+esc(latency)+'</span></button>';
  }).join('')+'</div></section>';
 }).join('');
}
let subscriptionPreviewGeneration=0;
let subscriptionPreviewData=null;
function withCachedPing(data){
 const cached=subscriptionPreviewData?.items||subscriptionPreviewData?.Items||[];
 const live=data?.items||data?.Items||[];
 if(!cached.length||!live.length)return data;
 const measurements=new Map();
 cached.forEach(group=>(group.items||group.Items||[]).forEach(item=>{
  const tag=item.tag||item.Tag,delay=Number(item.urlTestDelay??item.url_test_delay??0);
  if(tag&&delay>0)measurements.set(tag,{delay,type:item.latencyType||'TCP'});
 }));
 const key=Array.isArray(data.items)?'items':'Items';
 return {...data,[key]:live.map(group=>{
  const listKey=Array.isArray(group.items)?'items':'Items';
  return {...group,[listKey]:(group.items||group.Items||[]).map(item=>{
   const cachedValue=measurements.get(item.tag||item.Tag);
   return cachedValue?{...item,urlTestDelay:cachedValue.delay,latencyType:cachedValue.type}:item;
  })};
 })};
}
async function refreshSubscriptionPreview(){
 const root=$('servers'),generation=++subscriptionPreviewGeneration;
 try{
  const response=await fetch('/cgi-bin/subscription-preview',{credentials:'same-origin',cache:'no-store'});
  if(!response.ok)throw new Error('HTTP '+response.status);
  const data=await response.json();
  if(!Array.isArray(data?.items)&&!Array.isArray(data?.Items)){root.innerHTML='<p class="muted">'+esc(data?.message||'Сохранённый список серверов пока недоступен.')+'</p>';return;}
  subscriptionPreviewData=data;
  renderServers(data);
  const items=data.items||data.Items||[];
  if(!items.some(group=>(group.items||group.Items||[]).length))return;
  try{
   const pingResponse=await fetch('/cgi-bin/subscription-preview?ping=1',{credentials:'same-origin',cache:'no-store'});
   if(!pingResponse.ok)throw new Error('HTTP '+pingResponse.status);
   const result=await pingResponse.json();
   if(generation===subscriptionPreviewGeneration){subscriptionPreviewData=result;renderServers(result)}
  }catch(error){/* Keep the last saved ping results visible if a fresh test fails. */}
 }catch(error){root.innerHTML='<p class="muted">Не удалось загрузить сохранённые серверы: '+esc(error.message)+'</p>';}
}
async function refreshRouterMode(){
 try{
  const r=await fetch('/cgi-bin/router-mode?action=status',{credentials:'same-origin',cache:'no-store'});
  const d=await r.json();
  const enabled=!!d.router_mode;
  $('routerModeToggle').dataset.enabled=enabled?'true':'false';
  $('routerModeToggle').textContent=enabled?'Отключить прозрачный режим':'Включить прозрачный режим';
  $('modeLabel').textContent=enabled?'Прозрачный':'Локальный прокси';
  $('routerModeState').textContent=enabled?'Прозрачный режим включён ('+(d.tun||'TUN')+'). Автозапуск включён после перезагрузки.':'Прозрачный режим выключен.';
 }catch(e){$('routerModeState').textContent='Не удалось получить состояние прозрачного режима.'}
}
async function refresh(){
 // Логи и состояние загружаются независимо: сбой одного CGI не скрывает другое.
 const logTask=(async()=>{
  try{const lr=await fetch('/cgi-bin/log',{credentials:'same-origin',cache:'no-store'});$('logs').textContent=lr.ok?(await lr.text()):'Журнал недоступен (HTTP '+lr.status+').'}
  catch(e){$('logs').textContent='Не удалось загрузить журнал: '+e.message}
 })();
 const routerTask=refreshRouterMode();
 let local=null,localError='';
 try{
  const response=await fetch('/cgi-bin/status',{credentials:'same-origin',cache:'no-store'});
  if(!response.ok)throw new Error('HTTP '+response.status);
  local=await response.json();
  if(typeof local.running!=='boolean')throw new Error('Некорректный ответ CGI status');
 }catch(e){localError=e.message}
 let s={},apiError='';
 try{s=await api('status')}catch(e){apiError=e.message}
 const apiState=String(s?.core?.coreState||s?.core?.core_state||'').toUpperCase();
 const apiStarted=apiState==='STARTED';
 const processAlive=local?.running===true;
 const running=processAlive;
 const waitingApi=processAlive&&!apiStarted;
 const degraded=waitingApi;
 const overviewStatus=$('overviewStatus');
 if(overviewStatus){
  overviewStatus.textContent=running?(apiStarted?'РАБОТАЕТ':'CORE ЗАПУЩЕН'):local?'ОСТАНОВЛЕН':'НЕТ СВЯЗИ';
  overviewStatus.classList.toggle('status-live',running&&apiStarted);
 }
 if(local){
  $('state').textContent=running?(apiStarted?'Core работает':'Core запущен · API проверяется'):'Core остановлен';
  $('quickConnect').classList.toggle('connected',running);
  $('quickConnect').dataset.running=running?'true':'false';
  $('quickConnectLabel').textContent=running?'Отключить':'Подключить';
  $('quickConnect').setAttribute('aria-label',running?'Отключить Sulfat':'Подключить Sulfat');
  $('connectionPill').classList.toggle('online',running&&apiStarted);
  $('connectionPill').classList.toggle('degraded',degraded);
  $('connectionPill').classList.toggle('offline',!processAlive);
  $('start').textContent=running?'Обновить подписку / перезапустить':'Подключить';
  $('coreState').textContent=apiState||(processAlive?'Состояние API неизвестно':'Не запущен');
  $('coreMessage').textContent=running?'Core API подтвердил состояние STARTED':degraded?'Процесс Core жив. API сообщает '+(apiState||'неизвестное состояние')+(apiError?' · '+apiError:'')+'. Процесс не остановлен.':'Основной процесс Hiddify Core не запущен';
  $('process').textContent=processAlive?'Активен':'Нет';
 }else{
  $('quickConnect').classList.remove('connected');$('quickConnect').dataset.running='unknown';$('quickConnectLabel').textContent='Подключить';$('quickConnect').setAttribute('aria-label','Подключить Sulfat');
  $('state').textContent='Ошибка проверки состояния';
  $('connectionPill').classList.remove('online','degraded');$('connectionPill').classList.add('offline');
  $('coreState').textContent='Состояние неизвестно';
  $('coreMessage').textContent='Не удалось проверить CGI status: '+localError+(apiError?' · API: '+apiError:'');
  $('process').textContent='Неизвестно';
 }
 const liveGroups=s?.proxies?.items||s?.proxies?.Items||[];
 if(Array.isArray(liveGroups)&&liveGroups.some(g=>(g.items||g.Items||[]).length))renderServers(s.proxies);
 await Promise.allSettled([logTask,routerTask]);
}
function lines(id){return $(id).value.split(/[\r\n,]+/).map(x=>x.trim()).filter(Boolean)}
function selectedDns(selectId,customId){return $(selectId).value==='custom'?$(customId).value.trim():$(selectId).value}
function makeSettings(){
 const remote=selectedDns('remoteDns','remoteDnsCustom');
 let direct=selectedDns('directDns','directDnsCustom');
 // 1.1.1.1 was the old panel default; migrate that default to the router's system resolver.
 if(direct==='1.1.1.1')direct='local';
 if(!remote||!direct)throw new Error('Укажи оба DNS-сервера');
 const proxyDomains=lines('proxyDomains'),proxyIps=lines('proxyIps'),directDomains=lines('directDomains'),directIps=lines('directIps');
 for(const [label,items] of [['Домены прокси',proxyDomains],['IP прокси',proxyIps],['Домены direct',directDomains],['IP direct',directIps]])if(items.some(x=>/\s/.test(x)))throw new Error(label+': одна запись на строку, без пробелов');
 const rules=[
  {list_order:1,enabled:true,name:'Локальные имена напрямую',outbound:'direct',domain_suffixes:['lan','local','home.arpa']},
  {list_order:2,enabled:true,name:'Локальные сети напрямую',outbound:'direct',ip_cidrs:['10.0.0.0/8','172.16.0.0/12','192.168.0.0/16','127.0.0.0/8','169.254.0.0/16','100.64.0.0/10','::1/128','fc00::/7','fe80::/10','ff00::/8']},
  {list_order:5,enabled:true,name:'Sulfat — вручную через прокси',outbound:'proxy',domain_suffixes:proxyDomains,ip_cidrs:proxyIps},
  {list_order:10,enabled:true,name:'RU Direct',outbound:'direct',rule_set:['https://raw.githubusercontent.com/hiddify/hiddify-geo/rule-set/country/geosite-ru.srs','https://raw.githubusercontent.com/hiddify/hiddify-geo/rule-set/country/geoip-ru.srs']},
  {list_order:20,enabled:true,name:'Sulfat — вручную напрямую',outbound:'direct',domain_suffixes:directDomains,ip_cidrs:directIps}
 ].filter(rule=>rule.rule_set?.length||rule.domain_suffixes?.length||rule.ip_cidrs?.length);
 return {'remote-dns-address':remote,'direct-dns-address':direct,'remote-dns-domain-strategy':'prefer_ipv4','direct-dns-domain-strategy':'prefer_ipv4','route-rule':{rules}};
}
$('remoteDns').onchange=()=>{$('remoteDnsCustom').hidden=$('remoteDns').value!=='custom'};
$('directDns').onchange=()=>{$('directDnsCustom').hidden=$('directDns').value!=='custom'};
async function saveSubscriptionValue(value,quiet=false){
 value=String(value||'').trim();if(!value)throw new Error('Вставь ссылку подписки');
 const r=await fetch('/cgi-bin/save-subscription',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded','X-Sulfat-Action':'1'},body:'action=1&subscription='+encodeURIComponent(value),credentials:'same-origin'});
 const out=await r.json();if(!r.ok||out.error)throw new Error(out.error||'Не удалось сохранить ссылку');
 if(out.active)$('subscription').value=value;
 if(!quiet)toast(out.message||'Подписка сохранена в списке');
 await refreshSubscriptionList();
 await refreshSubscriptionPreview();
 return out;
}
async function refreshSubscriptionList(){
 const root=$('subscriptionList');if(!root)return;
 try{
  const response=await fetch('/cgi-bin/subscription-list',{credentials:'same-origin',cache:'no-store'});
  if(!response.ok)throw new Error('HTTP '+response.status);
  const data=await response.json(),items=Array.isArray(data.items)?data.items:[];
  if(!items.length){root.innerHTML='<p class="muted">Пока нет сохранённых подписок. Добавь первую ссылку выше.</p>';return}
  root.innerHTML=items.map(item=>'<div class="subscription-entry '+(item.active?'active':'')+'"><div class="subscription-entry-info"><b>'+esc(item.name)+'</b><small>'+(item.active?'● Активная подписка':'Сохранена')+' · '+esc(item.id)+'</small></div><div class="subscription-entry-actions"><button class="button button-quiet" data-use-sub="'+esc(item.id)+'" data-url="'+esc(item.url)+'">'+(item.active?'Выбрана':'Использовать')+'</button><button class="button button-danger-quiet" data-delete-sub="'+esc(item.id)+'">Удалить</button></div></div>').join('');
 }catch(error){root.innerHTML='<p class="muted">Не удалось загрузить список: '+esc(error.message)+'</p>'}
}
$('saveSubscription').onclick=async()=>{try{await saveSubscriptionValue($('subscription').value)}catch(e){toast(e.message)}};
$('subscriptionList').addEventListener('click',async event=>{
 const use=event.target.closest('[data-use-sub]'),del=event.target.closest('[data-delete-sub]');
 if(use){try{
  const response=await fetch('/cgi-bin/subscription-select',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded','X-Sulfat-Action':'1'},body:'action=1&id='+encodeURIComponent(use.dataset.useSub),credentials:'same-origin'});
  const result=await response.json();if(!response.ok||result.error)throw new Error(result.error||'Не удалось выбрать подписку');
  $('subscription').value=use.dataset.url;
  toast('Сохранённая подписка выбрана без повторной загрузки. Нажми «Подключить».');
  await refreshSubscriptionList();await refreshSubscriptionPreview();
 }catch(e){toast(e.message)}}
 if(del){const id=del.dataset.deleteSub;if(!confirm('Удалить эту подписку? Остальные подписки останутся.'))return;
  try{const r=await fetch('/cgi-bin/delete-subscription',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded','X-Sulfat-Action':'1'},body:'action=1&id='+encodeURIComponent(id),credentials:'same-origin'});const d=await r.json();if(!r.ok||d.error)throw new Error(d.error||'Не удалось удалить подписку');toast(d.message||'Подписка удалена');await refreshSubscriptionList();await refreshSubscriptionPreview();const list=await (await fetch('/cgi-bin/subscription-list',{cache:'no-store'})).json();const active=list.items?.find(x=>x.active);$('subscription').value=active?.url||'';refresh();}catch(e){toast(e.message)}
 }
});
async function connectNow(){
 try{
  const routerEnabled=$('routerModeToggle').dataset.enabled==='true';
  const isRunning=$('quickConnect').dataset.running==='true';
  if(routerEnabled){
   const action=isRunning?'disable':'enable';
   const response=await fetch('/cgi-bin/router-mode?action='+action,{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:'action=1',credentials:'same-origin'});
   const result=await response.json();if(!response.ok||result.error)throw new Error(result.error||(action==='enable'?'Не удалось запустить прозрачное подключение':'Не удалось отключить прозрачный режим'));
   if(action==='disable'){
    const stopped=await fetch('/cgi-bin/stop',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:'action=1',credentials:'same-origin'});
    const stopResult=await stopped.json();if(!stopped.ok||stopResult.error)throw new Error(stopResult.error||'Маршрутизация отключена, но Core не удалось остановить');
   }
   toast(action==='enable'?'Прозрачное подключение Sulfat активно':'Sulfat полностью отключён');await refresh();return;
  }
  if(isRunning){
   const response=await fetch('/cgi-bin/stop',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:'action=1',credentials:'same-origin'});
   const result=await response.json();if(!response.ok||result.error)throw new Error(result.error||'Не удалось отключить Sulfat');
   toast('Sulfat отключён');await refresh();return;
  }
  const value=$('subscription').value.trim();if(!value){toast('Сначала выбери или добавь подписку');activateView('connection');return}
  if($('routerModeToggle').dataset.enabled==='true'){
   const response=await fetch('/cgi-bin/router-mode?action=enable',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:'action=1',credentials:'same-origin'});
   const result=await response.json();if(!response.ok||result.error)throw new Error(result.error||'Не удалось запустить прозрачное подключение');
   toast('Прозрачное подключение Sulfat активно');await refresh();return;
  }
  const settings=JSON.stringify(makeSettings());
  toast('Проверяю DNS и правила, затем запускаю Core…');
  const body='action=1&subscription='+encodeURIComponent(value)+'&settings='+encodeURIComponent(settings);
  const r=await fetch('/cgi-bin/start',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded','X-Sulfat-Action':'1'},body,credentials:'same-origin'});
  const out=await r.json();if(!r.ok||out.error)throw new Error(out.error||'Не удалось запустить Core');
  toast(out.api_ready===false?'Core запущен, API ещё проверяет готовность.':'Sulfat подключается');setTimeout(refresh,1800)
 }catch(e){toast(e.message);refresh()}
}
$('start').onclick=connectNow;
$('quickConnect').onclick=connectNow;
$('stop').onclick=async()=>{try{const r=await fetch('/cgi-bin/stop',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:'action=1',credentials:'same-origin'});const out=await r.json();if(!r.ok||out.error)throw new Error(out.error||'Не удалось остановить Core');toast('Core остановлен');refresh()}catch(e){toast(e.message)}};
$('refresh').onclick=refresh;
$('deleteSubscription').onclick=async()=>{const active=await (await fetch('/cgi-bin/subscription-list',{cache:'no-store'})).json().catch(()=>({items:[]}));const current=active.items?.find(x=>x.active);if(!current){toast('Нет активной подписки');return}if(!confirm('Удалить активную подписку? Остальные останутся.'))return;try{const r=await fetch('/cgi-bin/delete-subscription',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded','X-Sulfat-Action':'1'},body:'action=1&id='+encodeURIComponent(current.id),credentials:'same-origin'});const d=await r.json();if(!r.ok||d.error)throw new Error(d.error||'Ошибка удаления');toast(d.message||'Подписка удалена');$('subscription').value='';await refreshSubscriptionList();const list=await (await fetch('/cgi-bin/subscription-list',{cache:'no-store'})).json();const next=list.items?.find(x=>x.active);$('subscription').value=next?.url||'';await refreshSubscriptionPreview();refresh()}catch(e){toast(e.message)}};
$('testAll').onclick=async()=>{try{const state=await api('status');if(state?.proxies){toast('Проверяю задержку через Core…');await api('urltest',{tag:'select'});setTimeout(refresh,1000)}else{toast('Проверяю доступность серверов…');await refreshSubscriptionPreview()}}catch(e){toast(e.message);await refreshSubscriptionPreview()}};
$('servers').addEventListener('click',async e=>{
 const server=e.target.closest('[data-outbound]'),test=e.target.closest('[data-test-group]');
 try{
  if(server){const state=await api('status');if(!state?.proxies){toast('Для выбора сервера сначала подключи Core');return}await api('select',{groupTag:server.dataset.group,outboundTag:server.dataset.outbound});toast('Сервер выбран');refresh()}
  else if(test){const state=await api('status');if(state?.proxies){await api('urltest',{tag:test.dataset.testGroup});toast('Проверка задержки запущена');setTimeout(refresh,1200)}else{await refreshSubscriptionPreview();toast('Проверка доступности завершена')}}
 }catch(err){toast(err.message)}
});
$('routerCheck').onclick=async()=>{
 const root=$('routerCheckResult');root.textContent='Проверяю системные компоненты…';
 try{
  const r=await fetch('/cgi-bin/router-check',{credentials:'same-origin',cache:'no-store'});const d=await r.json();
  const items=[['nftables',d.nftables],['firewall4',d.fw4_available],['iproute2',d.iproute2],['iptables (только проверка)',d.iptables],['ip6tables',d.ip6tables],['root',d.root],['/dev/net/tun',d.tun_device],['nfnetlink_queue + nft_queue',d.nfqueue_ready],['Таблица маршрутов 2022 свободна',d.route_table_2022_free],['Приоритеты 9000–9010 / 32768 свободны',d.route_rule_priorities_free],['Hiddify Core',d.hiddify_core]];
  root.innerHTML=items.map(([name,ok])=>'<div class="check-item"><span>'+esc(name)+'</span><b class="'+(ok?'yes':'no')+'">'+(ok?'есть':'не найдено')+'</b></div>').join('')+'<div class="router-check-note">'+(d.router_mode_enabled?'Прозрачный режим включён.':'Прозрачный режим выключен. Он использует временные правила; проверка на целевом роутере ещё обязательна.')+'</div>';
 }catch(e){root.textContent='Не удалось проверить компоненты: '+e.message}
};
$('routerModeToggle').onclick=async()=>{
 const button=$('routerModeToggle'),was=button.dataset.enabled==='true',action=was?'disable':'enable';
 button.disabled=true;
 try{
  const r=await fetch('/cgi-bin/router-mode?action='+action,{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:'action=1',credentials:'same-origin'});
  const d=await r.json();
  if(!r.ok||d.error)throw new Error(d.error||'Не удалось изменить режим');
  toast(was?'Прозрачный режим отключён':'Прозрачный режим включён');
  await refreshRouterMode();refresh();
 }catch(e){toast(e.message);await refreshRouterMode()}
 finally{button.disabled=false}
};
async function restoreSubscription(){
 try{const r=await fetch('/cgi-bin/subscription-info',{credentials:'same-origin',cache:'no-store'});const d=await r.json();if(d.subscription)$('subscription').value=d.subscription;}catch{}
 // Restore the saved server list and persistent ping results before Core starts.
 await refreshSubscriptionPreview();
}
restoreSubscription();
refreshSubscriptionList();
refresh();
setInterval(refresh,5000);

const viewTitles={overview:'Обзор',connection:'Подключение',routes:'DNS и маршруты',servers:'Серверы',system:'Система и логи'};
function activateView(name){
 if(!viewTitles[name])name='overview';
 document.querySelectorAll('[data-view-panel]').forEach(panel=>{
  const active=panel.dataset.viewPanel===name;
  panel.hidden=!active;
  panel.classList.toggle('active',active);
 });
 document.querySelectorAll('[data-view-target]').forEach(button=>{
  const active=button.dataset.viewTarget===name;
  button.classList.toggle('active',active);
  if(button.classList.contains('nav-item')){
   if(active)button.setAttribute('aria-current','page');
   else button.removeAttribute('aria-current');
  }
 });
 const title=$('currentSection');if(title)title.textContent=viewTitles[name];
}
document.addEventListener('click',event=>{
 const target=event.target.closest('[data-view-target]');
 if(!target)return;
 event.preventDefault();
 activateView(target.dataset.viewTarget);
});
async function restorePanelSettings(){
 try{
  const response=await fetch('/cgi-bin/panel-settings',{credentials:'same-origin',cache:'no-store'});
  if(!response.ok)return;
  const settings=await response.json();
  const setDns=(selectId,customId,value)=>{
   if(typeof value!=='string'||!value)return;
   const select=$(selectId),custom=$(customId);
   const exists=Array.from(select.options).some(option=>option.value===value);
   if(exists){select.value=value;custom.hidden=true;}
   else{select.value='custom';custom.value=value;custom.hidden=false;}
  };
  setDns('remoteDns','remoteDnsCustom',settings['remote-dns-address']);
  setDns('directDns','directDnsCustom',settings['direct-dns-address']==='1.1.1.1'?'local':settings['direct-dns-address']);
  const rules=settings['route-rule']?.rules||[];
  const proxy=rules.find(rule=>rule.name==='Sulfat — вручную через прокси');
  const direct=rules.find(rule=>rule.name==='Sulfat — вручную напрямую');
  $('proxyDomains').value=(proxy?.domain_suffixes||[]).join('\n');
  $('proxyIps').value=(proxy?.ip_cidrs||[]).join('\n');
  $('directDomains').value=(direct?.domain_suffixes||[]).join('\n');
  $('directIps').value=(direct?.ip_cidrs||[]).join('\n');
 }catch(error){/* Settings are optional until the first successful profile start. */}
}
const refreshLogsButton=$('refreshLogs');if(refreshLogsButton)refreshLogsButton.onclick=refresh;
activateView('overview');
restorePanelSettings();
