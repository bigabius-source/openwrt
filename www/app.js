const $=id=>document.getElementById(id);
function toast(s){const t=$('toast');t.textContent=s;t.classList.add('show');setTimeout(()=>t.classList.remove('show'),2800)}
function esc(s){return String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))}
function isCoreRunning(){return document.querySelector('[data-quick-connect]')?.dataset.running==='true'}
function setQuickConnectState(running){document.querySelectorAll('[data-quick-connect]').forEach(button=>{button.classList.toggle('connected',running===true);button.dataset.running=running===null?'unknown':running?'true':'false';button.setAttribute('aria-label',running?'Отключить Sulfat':'Подключить Sulfat');const label=button.querySelector('.quick-connect-label');if(label)label.textContent=running?'Отключить':'Подключить';});}
async function api(action,body){const options={method:body===undefined?'GET':'POST',credentials:'same-origin'};if(body!==undefined){options.headers={'Content-Type':'application/json'};options.body=JSON.stringify(body)}const r=await fetch('/cgi-bin/api?action='+encodeURIComponent(action),options);const t=await r.text();let j;try{j=JSON.parse(t)}catch{throw new Error(t||'Некорректный ответ сервера')}if(!r.ok||j.error)throw new Error(j.error||'Ошибка запроса');return j}
function renderServers(data){
 const root=$('servers'),groups=data?.items||data?.Items||[];
 const poolIndex=subscriptionPreviewData?.items||subscriptionPreviewData?.Items||[];
 const poolLookup=new Map(poolIndex.flatMap(group=>(group.items||group.Items||[]).map(item=>[item.tag||item.Tag,item])));
 const isGroupType=it=>{const type=String(it.type||it.Type||'').toLowerCase(),tag=String(it.tag||it.Tag||'').toLowerCase();return ['selector','urltest','url-test','balancer','loadbalance','direct','block','dns'].includes(type)||['lowest','balance'].includes(tag)||(it.items||it.Items||[]).length>0};
 const selectorGroups=groups.filter(g=>String(g.tag||g.Tag||'').toLowerCase()==='select');
 const sourceGroups=selectorGroups.length?selectorGroups:groups.filter(g=>!['lowest','balance'].includes(String(g.tag||g.Tag||'').toLowerCase()));
 const visibleGroups=sourceGroups.map(g=>({...g,items:(g.items||g.Items||[]).filter(it=>it.isVisible!==false&&it.is_visible!==false&&!isGroupType(it))})).filter(g=>(g.items||[]).length);
 if(!visibleGroups.length){root.innerHTML='<p class="muted">Реальные серверы в сохранённой подписке пока не найдены.</p>';return}
 root.innerHTML=visibleGroups.map(g=>{
  const group=g.tag||g.Tag||'Группа',selected=g.selected||g.Selected||'',manualSelection=connectionPolicy.mode==='manual'?connectionPolicy.outbound:'',items=g.items||g.Items||[];
  const visible=items;
  return '<section class="server-group"><div class="server-group-head"><strong>'+esc(group)+'</strong><div><small>'+visible.length+' серверов</small> <button class="ghost" data-test-group="'+esc(group)+'">Пинг</button></div></div><div class="server-list">'+visible.map(it=>{
   const tag=it.tag||it.Tag||'',poolItem=poolLookup.get(tag),name=poolItem?.tagDisplay||it.tagDisplay||it.tag_display||tag,delay=it.urlTestDelay??it.url_test_delay??0,primary=!!manualSelection&&tag===manualSelection,fallbackActive=connectionPolicy.failover_active&&connectionPolicy.active_outbound===tag,active=fallbackActive||(manualSelection?primary:(selected?tag===selected:!!(it.isSelected||it.is_selected))),sources=(poolItem?.sources||it.sources||[]).join(' · ');
   const kind=it.latencyType||'Core URL Test',latency=delay>=65000?'нет ответа':(delay>0?kind+' ≈'+Math.round(delay/2)+' мс (RTT/2)':(kind==='Core URL Test'?'не измерено':'—'));
   return '<button class="server-option '+(fallbackActive?'active fallback-active':(primary?'primary':(active?'active':'')))+'" data-group="'+esc(group)+'" data-outbound="'+esc(tag)+'"><span class="server-name">'+esc(name)+'</span><span class="server-meta">'+(fallbackActive?'● Резерв используется · ':primary?'Основной сервер · ':active?'● ':'')+esc(latency)+(sources?' · '+esc(sources):'')+'</span></button>';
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
 const root=$('servers');
 try{
  const response=await fetch('/cgi-bin/subscription-preview',{credentials:'same-origin',cache:'no-store'});
  if(!response.ok)throw new Error('HTTP '+response.status);
  const data=await response.json();
  if(!Array.isArray(data?.items)&&!Array.isArray(data?.Items)){root.innerHTML='<p class="muted">'+esc(data?.message||'Сохранённый список серверов пока недоступен.')+'</p>';return;}
  subscriptionPreviewData=data;
  renderServers(data);
 }catch(error){root.innerHTML='<p class="muted">Не удалось загрузить сохранённые серверы: '+esc(error.message)+'</p>';}
}
async function refreshRouterMode(){
 try{
  const r=await fetch('/cgi-bin/router-mode?action=status',{credentials:'same-origin',cache:'no-store'});
  const d=await r.json();
  const enabled=!!d.router_mode,persistent=!!d.persistent_mode;
  $('routerModeToggle').dataset.enabled=enabled?'true':'false';
  $('routerModeToggle').dataset.persistent=persistent?'true':'false';
  $('routerModeToggle').textContent=enabled?'Отключить прозрачный режим':'Включить прозрачный режим';
  $('modeLabel').textContent=persistent?'Прозрачный режим': 'Локальный прокси';
  $('routerModeState').textContent=enabled?'Прозрачный режим включён ('+(d.tun||'TUN')+'). Автовосстановление включено.':persistent?'Прозрачный режим временно выключен. Нажми кнопку подключения, чтобы включить его снова.':'Работает режим локального прокси.';
  if(enabled&&$('psiphonMode')?.value==='auto'&&d.psiphon_failover==='standalone')$('routerModeState').textContent+=' Автоматический резерв Psiphon активен: подписка недоступна.';
  else if(enabled&&$('psiphonMode')?.value==='auto'&&d.psiphon_failover==='subscription')$('routerModeState').textContent+=' Автоматический резерв Psiphon ожидает отказа всех серверов подписки.';
 }catch(e){$('routerModeState').textContent='Не удалось получить состояние прозрачного режима.'}
}
async function refreshConnectionPolicyStatus(){
 try{
  const response=await fetch('/cgi-bin/connection-mode',{credentials:'same-origin',cache:'no-store'});
  if(!response.ok)return;
  const saved=await response.json();
  const previous=connectionPolicy.failover_active+'|'+connectionPolicy.active_outbound+'|'+connectionPolicy.mode+'|'+connectionPolicy.outbound;
  connectionPolicy={...connectionPolicy,mode:['auto','manual','round_robin'].includes(saved.mode)?saved.mode:connectionPolicy.mode,outbound:saved.outbound||'',interval:saved.interval||connectionPolicy.interval,failover_active:saved.failover_active===true,active_outbound:saved.active_outbound||''};
  const note=$('connectionFailoverStatus');
  if(note){
   if(connectionPolicy.mode==='manual'&&connectionPolicy.failover_active)note.textContent='Основной сервер недоступен. Сейчас работает резервный режим Авто — минимальный пинг. После восстановления основного Sulfat вернётся к нему.';
   else if(connectionPolicy.mode==='manual')note.textContent='Защита включена: Sulfat проверяет выбранный сервер раз в минуту, при отказе переключается на минимальный пинг и возвращается после восстановления.';
   else if(connectionPolicy.mode==='auto')note.textContent='Автоматический выбор сервера с минимальным подтверждённым пингом.';
   else note.textContent='Round Robin распределяет новые соединения между доступными серверами.';
  }
  if(previous!==connectionPolicy.failover_active+'|'+connectionPolicy.active_outbound+'|'+connectionPolicy.mode+'|'+connectionPolicy.outbound&&subscriptionPreviewData)renderServers(subscriptionPreviewData);
 }catch(error){/* Keep the last known policy state. */}
}
async function refresh(){
 // Логи и состояние загружаются независимо: сбой одного CGI не скрывает другое.
 const policyTask=refreshConnectionPolicyStatus();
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
  setQuickConnectState(running);
  $('connectionPill').classList.toggle('online',running&&apiStarted);
  $('connectionPill').classList.toggle('degraded',degraded);
  $('connectionPill').classList.toggle('offline',!processAlive);
  $('coreState').textContent=apiState||(processAlive?'Состояние API неизвестно':'Не запущен');
  $('coreMessage').textContent=running?'Core API подтвердил состояние STARTED':degraded?'Процесс Core жив. API сообщает '+(apiState||'неизвестное состояние')+(apiError?' · '+apiError:'')+'. Процесс не остановлен.':'Основной процесс Hiddify Core не запущен';
  $('process').textContent=processAlive?'Активен':'Нет';
 }else{
  setQuickConnectState(null);
  $('state').textContent='Ошибка проверки состояния';
  $('connectionPill').classList.remove('online','degraded');$('connectionPill').classList.add('offline');
  $('coreState').textContent='Состояние неизвестно';
  $('coreMessage').textContent='Не удалось проверить CGI status: '+localError+(apiError?' · API: '+apiError:'');
  $('process').textContent='Неизвестно';
 }
 const liveGroups=s?.proxies?.items||s?.proxies?.Items||[];
 if(Array.isArray(liveGroups)&&liveGroups.some(g=>(g.items||g.Items||[]).length))renderServers(s.proxies);
 await Promise.allSettled([logTask,routerTask,policyTask]);
}
function lines(id){return $(id).value.split(/[\r\n,]+/).map(x=>x.trim()).filter(Boolean)}
function selectedDns(selectId,customId){return $(selectId).value==='custom'?$(customId).value.trim():$(selectId).value}
const RULE_LISTS={
 proxyDomains:{placeholder:'youtube.com',label:'Домен для прокси'},
 proxyIps:{placeholder:'203.0.113.10 или 198.51.100.0/24',label:'IP или CIDR для прокси'},
 directDomains:{placeholder:'example.ru',label:'Домен для прямого подключения'},
 directIps:{placeholder:'192.0.2.10 или 192.0.2.0/24',label:'IP или CIDR для прямого подключения'}
};
function ruleRowMarkup(id,value=''){
 const config=RULE_LISTS[id];
 return '<div class="rule-entry" data-rule-entry><input type="text" data-rule-value autocomplete="off" spellcheck="false" aria-label="'+esc(config.label)+'" placeholder="'+esc(config.placeholder)+'" value="'+esc(value)+'"><button class="button button-danger-quiet rule-remove" type="button" data-rule-remove="'+esc(id)+'" aria-label="Удалить строку">Удалить</button></div>';
}
function renderRuleList(id,values=[]){
 const root=$(id),items=Array.isArray(values)?values.filter(value=>typeof value==='string'&&value.trim()):[];
 if(!root||!RULE_LISTS[id])return;
 root.innerHTML=items.length?items.map(value=>ruleRowMarkup(id,value.trim())).join(''):'<p class="rule-empty">Список пока пуст. Вставь список ниже или добавь строку.</p>';
}
function addRuleRow(id,value=''){
 const root=$(id);
 if(!root||!RULE_LISTS[id])return;
 root.querySelector('.rule-empty')?.remove();
 root.insertAdjacentHTML('beforeend',ruleRowMarkup(id,value));
}
function importRuleList(id){
 const input=$(id+'Bulk'),root=$(id);
 if(!input||!root)return;
 const values=input.value.split(/[\s,;]+/).map(value=>value.trim()).filter(Boolean);
 if(!values.length){toast('Вставь домены или IP — по одному на строку.');return;}
 const existing=new Set(readRuleList(id));
 let added=0;
 values.forEach(value=>{if(!existing.has(value)){addRuleRow(id,value);existing.add(value);added++;}});
 input.value='';
 toast(added?'Добавлено записей: '+added:'Такие записи уже есть в списке.');
}
function readRuleList(id){
 const root=$(id);
 return root?Array.from(root.querySelectorAll('[data-rule-value]')).map(input=>input.value.trim()).filter(Boolean):[];
}
document.addEventListener('click',event=>{
 const bulk=event.target.closest('[data-rule-import]');
 if(bulk){importRuleList(bulk.dataset.ruleImport);return;}
 const add=event.target.closest('[data-rule-add]');
 if(add){addRuleRow(add.dataset.ruleAdd);return;}
 const remove=event.target.closest('[data-rule-remove]');
 if(!remove)return;
 const id=remove.dataset.ruleRemove,row=remove.closest('[data-rule-entry]');
 row?.remove();
 if($(id)&&!$(id).querySelector('[data-rule-entry]'))renderRuleList(id,[]);
});
Object.keys(RULE_LISTS).forEach(id=>renderRuleList(id,[]));
let connectionPolicy={mode:'auto',outbound:'',interval:'5m',failover_active:false,active_outbound:''};
async function saveConnectionPolicy(patch){
 const next={...connectionPolicy,...patch};
 const response=await fetch('/cgi-bin/connection-mode',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(next),credentials:'same-origin'});
 const result=await response.json();if(!response.ok||result.error)throw new Error(result.error||'Не удалось сохранить режим');
 connectionPolicy={...next,failover_active:false,active_outbound:next.outbound||''};
 const mode=$('connectionMode');if(mode)mode.value=next.mode;
 const interval=$('pingInterval');if(interval)interval.value=next.interval;
 if(!result.applied&&isCoreRunning())toast('Настройка сохранена; Core ещё не подтвердил её применение. Проверь состояние API.');
 return result;
}
async function restoreConnectionPolicy(){
 try{
  const response=await fetch('/cgi-bin/connection-mode',{credentials:'same-origin',cache:'no-store'});
  if(!response.ok)return;
  const saved=await response.json();
  connectionPolicy={mode:['auto','manual','round_robin'].includes(saved.mode)?saved.mode:'auto',outbound:saved.outbound||'',interval:['1m','3m','5m','10m','15m'].includes(saved.interval)?saved.interval:'5m',failover_active:saved.failover_active===true,active_outbound:saved.active_outbound||''};
  $('connectionMode').value=connectionPolicy.mode;
  $('pingInterval').value=connectionPolicy.interval;
  if(subscriptionPreviewData)renderServers(subscriptionPreviewData);
  await refresh();
 }catch(error){/* Defaults remain available if persistent settings cannot be read. */}
}
$('connectionMode').onchange=async()=>{
 const mode=$('connectionMode').value;
 try{await saveConnectionPolicy({mode});toast(mode==='auto'?'Автовыбор самого быстрого сервера включён':mode==='round_robin'?'Round Robin включён':'Ручной режим включён');}
 catch(error){$('connectionMode').value=connectionPolicy.mode;toast(error.message);}
};
$('pingInterval').onchange=async()=>{
 try{await saveConnectionPolicy({interval:$('pingInterval').value});toast('Интервал проверки сохранён на роутере. Переподключи Sulfat, чтобы Core применил его.');}
 catch(error){$('pingInterval').value=connectionPolicy.interval;toast(error.message);}
};
function makeSettings(){
 const remote=selectedDns('remoteDns','remoteDnsCustom');
 const direct=selectedDns('directDns','directDnsCustom');
 if(!remote||!direct)throw new Error('Укажи оба DNS-сервера');
 const proxyDomains=readRuleList('proxyDomains'),proxyIps=readRuleList('proxyIps'),directDomains=readRuleList('directDomains'),directIps=readRuleList('directIps');
 for(const [label,items] of [['Домены прокси',proxyDomains],['IP прокси',proxyIps],['Домены direct',directDomains],['IP direct',directIps]])if(items.some(x=>/\s/.test(x)))throw new Error(label+': одна запись на строку, без пробелов');
 const rules=[
  {list_order:1,enabled:true,name:'Локальные имена напрямую',outbound:'direct',domain_suffixes:['lan','local','home.arpa']},
  {list_order:2,enabled:true,name:'Локальные сети напрямую',outbound:'direct',ip_cidrs:['10.0.0.0/8','172.16.0.0/12','192.168.0.0/16','127.0.0.0/8','169.254.0.0/16','100.64.0.0/10','::1/128','fc00::/7','fe80::/10','ff00::/8']},
  {list_order:5,enabled:true,name:'Sulfat — вручную через прокси',outbound:'proxy',domain_suffixes:proxyDomains,ip_cidrs:proxyIps},
  {list_order:10,enabled:true,name:'RU Direct',outbound:'direct',rule_set:['https://raw.githubusercontent.com/bigabius-source/openwrt/7e11719027184e7d3a3c9ac7f74e293cb66deb05/assets/rules/geosite-ru.srs','https://raw.githubusercontent.com/bigabius-source/openwrt/7e11719027184e7d3a3c9ac7f74e293cb66deb05/assets/rules/geoip-ru.srs']},
  {list_order:20,enabled:true,name:'Sulfat — вручную напрямую',outbound:'direct',domain_suffixes:directDomains,ip_cidrs:directIps}
 ].filter(rule=>rule.rule_set?.length||rule.domain_suffixes?.length||rule.ip_cidrs?.length);
 const settings={'remote-dns-address':remote,'direct-dns-address':direct,'remote-dns-domain-strategy':'prefer_ipv4','direct-dns-domain-strategy':'prefer_ipv4','enable-clash-api':true,'clash-api-port':16756,'url-test-interval':Math.round(parseInt($('pingInterval')?.value||connectionPolicy.interval||'5m',10)*60),'balancer-strategy':'round-robin','route-rule':{rules}};
 const psiphonMode=$('psiphonMode')?.value||'off';
 if(psiphonMode==='auto'||psiphonMode==='psiphon'||psiphonMode==='standalone'){
  const region=$('psiphonRegion')?.value||'AUTO';
  if(!/^(AUTO|[A-Z]{2})$/.test(region))throw new Error('Некорректный регион Psiphon');
  settings['sulfat-psiphon-mode']=psiphonMode;
  settings['sulfat-psiphon-region']=region;
  if(psiphonMode==='psiphon'){
   settings['chain-status']='unblocker';
   settings.unblocker={mode:'psiphon',psiphon:{region,'protocol-mode':'auto'}};
  }
 }
 return settings;
}
$('remoteDns').onchange=()=>{$('remoteDnsCustom').hidden=$('remoteDns').value!=='custom'};
$('directDns').onchange=()=>{$('directDnsCustom').hidden=$('directDns').value!=='custom'};
function syncPsiphonControls(){
 const enabled=['auto','psiphon','standalone'].includes($('psiphonMode')?.value);
 $('psiphonRegionField').hidden=!enabled;
 $('psiphonRegion').disabled=!enabled;
}
$('psiphonMode').onchange=syncPsiphonControls;
syncPsiphonControls();
async function savePanelSettings(button,successMessage){
 button.disabled=true;
 try{
  const settings=JSON.stringify(makeSettings());
  const response=await fetch('/cgi-bin/save-settings',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded','X-Sulfat-Action':'1'},body:'action=1&settings='+encodeURIComponent(settings),credentials:'same-origin'});
  const result=await response.json();
  if(!response.ok||result.error||!result.saved)throw new Error(result.error||'Не удалось сохранить настройки');
  toast(result.runtime_updated===false?'Настройки сохранены на диск; runtime обновится при следующем запуске панели.':successMessage+' Для применения отключи и снова подключи Core.');
 }catch(error){toast(error.message)}
 finally{button.disabled=false}
}
$('saveRouteSettings').onclick=()=>savePanelSettings($('saveRouteSettings'),'DNS и правила сохранены.');
$('savePsiphonSettings').onclick=()=>savePanelSettings($('savePsiphonSettings'),'Настройки Psiphon сохранены.');
function friendlySubscriptionName(value){
 try{
  const url=new URL(String(value||''));
  const fragment=url.hash.slice(1);
  if(fragment){try{return decodeURIComponent(fragment)}catch{return fragment}}
  const protocol=({vless:'VLESS',vmess:'VMess',trojan:'Trojan',ss:'Shadowsocks',tuic:'TUIC',hy2:'Hysteria 2',hysteria2:'Hysteria 2',hiddify:'Hiddify',http:'HTTP',https:'HTTPS'})[url.protocol.slice(0,-1)]||'Подписка';
  return url.host?protocol+' · '+url.host:protocol;
 }catch{return 'Подписка'}
}
function displaySubscriptionName(item){
 const name=String(item?.name||'').trim();
 if(!name)return 'Подписка';
 try{return decodeURIComponent(name)}catch{return name}
}
let selectedSubscriptionUrl='';
let pendingSavedSubscription=null;
async function saveSubscriptionValue(value,quiet=false){
 value=String(value||'').trim();if(!value)throw new Error('Вставь ссылку подписки');
 const r=await fetch('/cgi-bin/save-subscription',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded','X-Sulfat-Action':'1'},body:'action=1&subscription='+encodeURIComponent(value),credentials:'same-origin'});
 const out=await r.json();if(!r.ok||out.error)throw new Error((out.error||'Не удалось сохранить ссылку')+(out.details?'\nПодробности: '+out.details:''));
 $('subscription').value='';
 if(out.active)selectedSubscriptionUrl=value;
 if(out.id){
  const current=Array.from($('subscriptionList').querySelectorAll('[data-use-sub]')).map(button=>({id:button.dataset.useSub,url:button.dataset.url,name:button.closest('.subscription-entry')?.querySelector('b')?.textContent||'Подписка',active:button.textContent==='Выбрана'}));
  pendingSavedSubscription={id:out.id,url:value,name:out.name||friendlySubscriptionName(value),active:!!out.active};
  if(!current.some(item=>item.id===out.id))current.push(pendingSavedSubscription);
  renderSubscriptionItems(current);
 }
 if(!quiet)toast(out.message||'Подписка добавлена в список ниже');
 await refreshSubscriptionList();
 await refreshSubscriptionPreview();
 return out;
}
function renderSubscriptionItems(items){
 const root=$('subscriptionList');if(!root)return;
 selectedSubscriptionUrl=items[0]?.url||selectedSubscriptionUrl||'';
 $('subscription').value='';
 if(!items.length){root.innerHTML='<p class="muted">Пока нет сохранённых подписок. Добавь первую ссылку выше.</p>';return}
 root.innerHTML=items.map(item=>'<div class="subscription-entry"><div class="subscription-entry-info"><b>'+esc(displaySubscriptionName(item))+'</b><small>Источник общего пула · '+esc(item.id)+'</small></div><div class="subscription-entry-actions"><button class="button button-quiet" data-refresh-sub="'+esc(item.id)+'">Обновить</button><button class="button button-danger-quiet" data-delete-sub="'+esc(item.id)+'">Удалить</button></div></div>').join('');
}
async function refreshSubscriptionList(){
 const root=$('subscriptionList');if(!root)return;
 try{
  const response=await fetch('/cgi-bin/subscription-list?ts='+Date.now(),{credentials:'same-origin',cache:'no-store'});
  if(!response.ok)throw new Error('HTTP '+response.status);
  const data=await response.json(),items=Array.isArray(data.items)?data.items:[];
  if(pendingSavedSubscription){
   if(!items.some(item=>item.id===pendingSavedSubscription.id))items.push(pendingSavedSubscription);
   else pendingSavedSubscription=null;
  }
  selectedSubscriptionUrl=items[0]?.url||'';
  renderSubscriptionItems(items);
 }catch(error){root.innerHTML='<p class="muted">Не удалось загрузить список подписок: '+esc(error.message)+'</p>'}
}
$('saveSubscription').onclick=async()=>{try{await saveSubscriptionValue($('subscription').value)}catch(e){toast(e.message)}};
$('subscriptionList').addEventListener('click',async event=>{
 const refreshButton=event.target.closest('[data-refresh-sub]');
 if(refreshButton){
  const id=refreshButton.dataset.refreshSub;
  if(!confirm('Обновить эту подписку сейчас?'))return;
  refreshButton.disabled=true;
  const originalText=refreshButton.textContent;
  refreshButton.textContent='Обновление…';
  try{
   const r=await fetch('/cgi-bin/refresh-subscription',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded','X-Sulfat-Action':'1'},body:'action=1&id='+encodeURIComponent(id),credentials:'same-origin'});
   const d=await r.json();
   if(!r.ok||d.error)throw new Error(d.error||'Не удалось обновить подписку');
   toast(d.message||('Подписка обновлена. VLESS: '+(d.vless??'—')+', HTTP: '+(d.http_vless??'—')));
   await refreshSubscriptionList();
   await refreshSubscriptionPreview();
   await refresh();
  }catch(error){toast(error.message);refreshButton.disabled=false;refreshButton.textContent=originalText;}
  return;
 }
 const del=event.target.closest('[data-delete-sub]');
 if(!del)return;
 const id=del.dataset.deleteSub;
 if(!confirm('Удалить этот источник? Серверы, которые есть в других подписках, останутся в общем пуле.'))return;
 if(pendingSavedSubscription?.id===id)pendingSavedSubscription=null;
 try{
  const r=await fetch('/cgi-bin/delete-subscription',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded','X-Sulfat-Action':'1'},body:'action=1&id='+encodeURIComponent(id),credentials:'same-origin'});
  const d=await r.json();
  if(!r.ok||d.error)throw new Error(d.error||'Не удалось удалить источник');
  toast(d.message||'Источник удалён');
  await refreshSubscriptionList();
  await refreshSubscriptionPreview();
  $('subscription').value='';
  await refresh();
 }catch(error){toast(error.message)}
});
async function connectNow(){
 try{
  const isRunning=isCoreRunning();
  const persistent=$('routerModeToggle').dataset.persistent==='true';
  const routerEnabled=$('routerModeToggle').dataset.enabled==='true';
  const selectedMode=$('psiphonMode')?.value||'off';
  
  // The actual Core process takes priority over the persistent transparent-mode preference.
  // A Core started from the subscription page must remain stoppable from the main dashboard.
  if(isRunning && !(selectedMode==='standalone'&&!routerEnabled)){
   const response=await fetch('/cgi-bin/stop',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:'action=1',credentials:'same-origin'});
   const result=await response.json();if(!response.ok||result.error)throw new Error(result.error||'Не удалось отключить Sulfat');
   toast('Sulfat отключён');await refresh();return;
  }
  // Replace a previously started local-only Psiphon/Core process with the
  // transparent router instance in one action; never stop an active router here.
  if(isRunning && selectedMode==='standalone'&&!routerEnabled){
   const response=await fetch('/cgi-bin/stop',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:'action=1',credentials:'same-origin'});
   const result=await response.json();if(!response.ok||result.error)throw new Error(result.error||'Не удалось подготовить Core к прозрачному режиму');
  }
  const settings=JSON.stringify(makeSettings());
  // Automatic failover is a transparent-router feature. Persist the selected
  // mode/settings before router-mode reads settings.json.
  if(persistent||selectedMode==='auto'){
   const saved=await fetch('/cgi-bin/save-settings',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded','X-Sulfat-Action':'1'},body:'action=1&settings='+encodeURIComponent(settings),credentials:'same-origin'});
   const savedResult=await saved.json();if(!saved.ok||savedResult.error||!savedResult.saved)throw new Error(savedResult.error||'Не удалось сохранить настройки перед запуском');
  }
  if((persistent||selectedMode==='auto')&&selectedMode!=='standalone'){
   const action=routerEnabled?'disable':'enable';
   const response=await fetch('/cgi-bin/router-mode?action='+action,{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:'action=1',credentials:'same-origin'});
   const result=await response.json();if(!response.ok||result.error)throw new Error(result.error||(action==='enable'?'Не удалось включить прозрачную маршрутизацию':'Не удалось отключить прозрачную маршрутизацию'));
   toast(action==='enable'?'Прозрачное подключение Sulfat активно':'Sulfat полностью отключён');
   await refresh();return;
  }
  const mode=selectedMode;
  if(mode==='standalone'){
   const saved=await fetch('/cgi-bin/save-settings',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded','X-Sulfat-Action':'1'},body:'action=1&settings='+encodeURIComponent(settings),credentials:'same-origin'});
   const savedResult=await saved.json();if(!saved.ok||savedResult.error||!savedResult.saved)throw new Error(savedResult.error||'Не удалось сохранить настройки Psiphon');
   toast('Запускаю Psiphon с правилами RU Direct и прозрачной маршрутизацией…');
   const r=await fetch('/cgi-bin/router-mode?action=enable',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:'action=1',credentials:'same-origin'});
   const out=await r.json();if(!r.ok||out.error)throw new Error(out.error||'Не удалось включить прозрачную маршрутизацию Psiphon');
   toast('Psiphon запущен: RU — напрямую, остальной трафик — через Psiphon');setTimeout(refresh,1800);return;
  }
  const value=$('subscription').value.trim()||selectedSubscriptionUrl;
  if(!value){toast('Сначала добавь и сохрани хотя бы одну подписку — она войдёт в общий пул');activateView('connection');return}
  toast('Проверяю DNS и правила, затем запускаю Core…');
  const body='action=1&subscription='+encodeURIComponent(value)+'&settings='+encodeURIComponent(settings);
  const r=await fetch('/cgi-bin/start',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded','X-Sulfat-Action':'1'},body,credentials:'same-origin'});
  const out=await r.json();if(!r.ok||out.error)throw new Error(out.error||'Не удалось запустить Core');
  toast(out.api_ready===false?'Core запущен, API ещё проверяет готовность.':'Sulfat подключается');setTimeout(refresh,1800)
 }catch(e){toast(e.message);refresh()}
}
document.querySelectorAll('[data-quick-connect]').forEach(button=>button.addEventListener('click',connectNow));
$('refresh').onclick=refresh;
$('testAll').onclick=async()=>{try{const state=await api('status');if(state?.proxies){toast('Проверяю задержку через Core…');await api('urltest',{tag:'select'});setTimeout(refresh,1000)}else{toast('Проверяю доступность серверов…');await refreshSubscriptionPreview()}}catch(e){toast(e.message);await refreshSubscriptionPreview()}};
$('servers').addEventListener('click',async e=>{
 const server=e.target.closest('[data-outbound]'),test=e.target.closest('[data-test-group]');
 try{
  if(server){const state=await api('status');if(!state?.proxies){toast('Для выбора сервера сначала подключи Core');return}await saveConnectionPolicy({mode:'manual',outbound:server.dataset.outbound});toast('Сервер закреплён вручную');refresh()}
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
 $('subscription').value='';
 await refreshSubscriptionList();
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
  setDns('directDns','directDnsCustom',settings['direct-dns-address']);
  const unblocker=settings.unblocker||{};
  $('psiphonMode').value=settings['sulfat-psiphon-mode']==='auto'?'auto':(settings['sulfat-psiphon-mode']==='standalone'?'standalone':(settings['chain-status']==='unblocker'&&unblocker.mode==='psiphon'?'psiphon':'off'));
  const region=String(settings['sulfat-psiphon-region']||unblocker.psiphon?.region||'AUTO').toUpperCase();
  $('psiphonRegion').value=Array.from($('psiphonRegion').options).some(option=>option.value===region)?region:'AUTO';
  syncPsiphonControls();
  const savedSeconds=Number(settings['url-test-interval']);const savedMinutes=Math.round(savedSeconds/60);if([1,3,5,10,15].includes(savedMinutes))$('pingInterval').value=savedMinutes+'m';
  const rules=settings['route-rule']?.rules||[];
  const proxy=rules.find(rule=>rule.name==='Sulfat — вручную через прокси');
  const direct=rules.find(rule=>rule.name==='Sulfat — вручную напрямую');
  renderRuleList('proxyDomains',proxy?.domain_suffixes||[]);
  renderRuleList('proxyIps',proxy?.ip_cidrs||[]);
  renderRuleList('directDomains',direct?.domain_suffixes||[]);
  renderRuleList('directIps',direct?.ip_cidrs||[]);
 }catch(error){/* Settings are optional until the first successful profile start. */}
}

async function watchSulfatUpdate(){
 const button=$('updateSulfat'),indicator=$('updateRecovery'),reload=$('updateRecoveryReload');
 if(indicator)indicator.hidden=false;
 if(reload)reload.hidden=true;
 const started=Date.now();
 let failures=0,reloadHintShown=false;
 const offerReload=()=>{if(reload)reload.hidden=false;reloadHintShown=true;};
 while(true){
  let controller,timer;
  try{
   controller=new AbortController();
   timer=setTimeout(()=>controller.abort(),4000);
   const response=await fetch('/cgi-bin/update-status?ts='+Date.now(),{credentials:'same-origin',cache:'no-store',signal:controller.signal});
   if(response.ok){
    failures=0;
    const state=await response.json();
    if(state.state==='success'){
     if(indicator)indicator.hidden=true;
     setTimeout(()=>window.location.reload(),700);
     return;
    }
    if(state.state==='error'){
     offerReload();
     const progress=$('updateProgress');if(progress)progress.classList.add('update-progress-error');
     const progressText=$('updateProgressText');if(progressText)progressText.textContent='Обновление завершилось с ошибкой. Проверь журнал и попробуй позже.';
     if(indicator)indicator.classList.add('update-recovery-error');
     const safety=$('updateSafetyText');if(safety)safety.hidden=true;
     button.disabled=false;
     toast('Обновление завершилось с ошибкой. Можно обновить страницу и проверить журнал.');
     return;
    }
   }else failures++;
  }catch(error){failures++;}
  finally{if(timer)clearTimeout(timer);}
  if((failures>=3||Date.now()-started>90000)&&!reloadHintShown)offerReload();
  await new Promise(resolve=>setTimeout(resolve,1800));
 }
}
async function runSulfatManagement(action){
 const update=action==='update';
 const button=$(update?'updateSulfat':'removeSulfat'),status=$('sulfatManagementStatus');
 if(!update&&!confirm('Полностью удалить Sulfat? Будут удалены подписки, кэш и настройки Sulfat. Настройки сети OpenWrt, LAN и WireGuard останутся нетронутыми.'))return;
 button.disabled=true;
 if(status)status.textContent=update?'Подготовка обновления…':'Готовлю удаление Sulfat…';
 if(update){const progress=$('updateProgress');if(progress){progress.hidden=false;progress.classList.remove('update-progress-paused','update-progress-error');progress.querySelector('.update-progress-track')?.removeAttribute('hidden');}if($('updateSafetyText'))$('updateSafetyText').hidden=false;if($('updateRecovery'))$('updateRecovery').classList.remove('update-recovery-error');if($('updateReload'))$('updateReload').hidden=true;$('updateProgressText').textContent='Запрашиваю обновление с GitHub…';}
 try{
  const endpoint=update?'/cgi-bin/system-update':'/cgi-bin/remove-sulfat';
  const response=await fetch(endpoint,{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded','X-Sulfat-Action':'1'},body:'action=1',credentials:'same-origin'});
  const result=await response.json();
  if(!response.ok||result.error)throw new Error(result.error||'Не удалось выполнить действие');
  if(!update){if(status)status.textContent=result.message||'Удаление запущено.';$('removeSulfat').disabled=true;$('updateSulfat').disabled=true;toast(result.message||'Удаление Sulfat запущено');return;}
  if(status)status.textContent='Обновление выполняется…';
  $('updateProgressText').textContent='Обновление выполняется…';
  toast('Обновление Sulfat запущено');
  await watchSulfatUpdate();
 }catch(error){if(status)status.textContent=error.message;const progress=$('updateProgress'),indicator=$('updateRecovery');if(progress)progress.hidden=true;if(indicator)indicator.hidden=true;toast(error.message);button.disabled=false;}
}
$('updateReload').onclick=()=>window.location.reload();
$('updateRecoveryReload').onclick=()=>window.location.reload();
$('updateSulfat').onclick=()=>runSulfatManagement('update');
$('removeSulfat').onclick=()=>runSulfatManagement('remove');

const refreshLogsButton=$('refreshLogs');if(refreshLogsButton)refreshLogsButton.onclick=refresh;
activateView('overview');
restorePanelSettings();
restoreConnectionPolicy();
