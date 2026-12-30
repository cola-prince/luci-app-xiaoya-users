'use strict';
'require view';
'require rpc';
'require ui';

const listUsers = rpc.declare({object:'luci.xiaoya.users', method:'list', expect:{'':{}}});
const createUser = rpc.declare({object:'luci.xiaoya.users', method:'create', params:['username','password'], expect:{'':{}}});
const resetPassword = rpc.declare({object:'luci.xiaoya.users', method:'reset_password', params:['id','password'], expect:{'':{}}});
const setDisabled = rpc.declare({object:'luci.xiaoya.users', method:'set_disabled', params:['id','disabled'], expect:{'':{}}});
const errorText = {
  invalid_username_or_password:'用户名仅允许 1–32 位英文字母、数字、点、下划线和连字符；密码至少 12 位。保留用户名不可使用。',
  invalid_password:'密码长度须为 12–128 位，且不能含控制字符。',
  protected_or_incompatible_user:'内置、已绑定外部身份或启用双重验证的账号不可修改，或用户接口不兼容。',
  create_rejected:'新增失败，请检查用户名是否已存在。',
  update_rejected:'更新失败，请重新刷新列表。',
  user_not_found:'用户不存在，请刷新。',
  container_down:'小雅容器未运行。',
  backup_failed:'用户备份失败，未修改账号。',
  busy:'管理操作正在执行，请稍后重试。',
  api_unavailable:'无法连接小雅内部接口。',
  incompatible_api:'小雅管理接口不兼容，请检查镜像更新。',
  too_many_users:'当前最多支持 100 个账号（含内置账号）。',
  unexpected_list_or_too_many_users:'账号数量超限或返回的数据不完整。',
  admin_token_missing:'小雅原生管理令牌不可用。'
};
function errorMessage(result) { return errorText[result && result.error] || '操作失败，请检查小雅服务。'; }
function statusCheck(result) { if (!result || result.ok !== true) throw new Error(errorMessage(result)); return result; }

return view.extend({
  load: function() { return listUsers().catch(function(){return {ok:false,error:'api_unavailable'};}); },
  render: function(data) {
    const self = this;
    const tableHost = E('div');
    let busy = false;
    const controls = [];
    function notify(msg, level) { ui.addNotification(null,E('p',{},[msg]), level || 'info'); }
    function setBusy(value) {
      busy=value;
      controls.forEach(function(btn){btn.disabled=value;});
    }
    async function refresh() {
      controls.length=0;
      tableHost.replaceChildren(E('p',{'class':'spinning'},['正在读取小雅账号…']));
      try { draw(statusCheck(await listUsers())); }
      catch(e){tableHost.replaceChildren(E('p',{},[e.message]));}
    }
    function button(label, css, click) {
      const btn=E('button',{'class':'cbi-button '+css,'type':'button','click':click},[label]);
      controls.push(btn);
      btn.disabled=busy;
      return btn;
    }
    function draw(res) {
      controls.length=0;
      if(!res || !res.ok){tableHost.replaceChildren(E('p',{},[errorMessage(res)]));return;}
      const rows=[E('tr',{'class':'tr table-titles'},['用户名','角色','状态','访问范围','操作'].map(function(s){return E('th',{'class':'th'},[s]);}))];
      res.users.forEach(function(user) {
        let actions;
        if(user.protected) actions=E('span',{'class':'label'},['受保护账号']);
        else actions=E('div',{},[
          button(user.disabled?'启用':'禁用',user.disabled?'cbi-button-apply':'cbi-button-negative',function(){
            if(busy)return;
            ui.showModal(user.disabled?'启用账号':'禁用账号',[
              E('p',{},[user.disabled?'启用后原有会话可能恢复访问。':'禁用后账号不能浏览或获取新链接；已签发的播放链接不会立即失效。']),
              E('p',{},[user.username]),
              E('div',{'class':'right'},[
                E('button',{'class':'cbi-button','click':ui.hideModal},['取消']),
                ' ',
                E('button',{'class':'cbi-button cbi-button-apply','click':function(){ui.hideModal();mutate(function(){return setDisabled(user.id,!user.disabled);});}},['确认'])
              ])
            ]);
          }),
          ' ',
          button('重置密码','cbi-button-edit',function(){if(!busy) passwordDialog(user);})
        ]);
        const role=user.role===2?'管理员':user.role===1?'游客':user.username==='dav'?'WebDAV 服务':'普通用户';
        rows.push(E('tr',{'class':'tr'},[
          E('td',{'class':'td'},[String(user.username||'')]),
          E('td',{'class':'td'},[role]),
          E('td',{'class':'td'},[user.disabled?'已禁用':'已启用']),
          E('td',{'class':'td'},[String(user.base_path||'/')]),
          E('td',{'class':'td'},[actions])
        ]));
      });
      tableHost.replaceChildren(E('table',{'class':'table cbi-section-table'},rows));
    }
    async function mutate(action) {
      if(busy)return;
      setBusy(true);
      try{
        const result=statusCheck(await action());
        if(result.warning) notify('账号已修改，但修改后的备份未完成。','warning');
        else notify('账号操作成功。');
        await refresh();
      }catch(e){notify(e.message,'error');await refresh();}
      finally{setBusy(false);}
    }
    function passwordDialog(user) {
      const uname=E('input',{'class':'cbi-input-text','type':'text','maxlength':32,'placeholder':'例如 family_01','autocomplete':'off'});
      const pwd=E('input',{'class':'cbi-input-password','type':'password','maxlength':128,'autocomplete':'new-password','placeholder':'12–128 位密码'});
      const confirm=E('input',{'class':'cbi-input-password','type':'password','maxlength':128,'autocomplete':'new-password','placeholder':'再次输入密码'});
      const error=E('p',{'class':'error'});
      const children=[];
      if(user) children.push(E('p',{},['账号：',String(user.username)]));
      else children.push(E('p',{},['用户名：']),uname);
      children.push(E('p',{},['密码：']),pwd,E('p',{},['确认密码：']),confirm,error,
        E('div',{'class':'right'},[
          E('button',{'class':'cbi-button','click':function(){pwd.value='';confirm.value='';ui.hideModal();}},['取消']),
          ' ',
          E('button',{'class':'cbi-button cbi-button-apply','click':function(){
            if(busy)return;
            const name=user?user.username:uname.value.trim();
            const password=pwd.value;
            if(!user && (!/^[A-Za-z0-9_.-]{1,32}$/.test(name)||/^(admin|guest|dav)$/i.test(name))){
              error.textContent='请输入有效的普通用户名。';return;
            }
            if(password.length<12||password.length>128||/[\x00-\x1F\x7F]/.test(password)){
              error.textContent='密码须为 12–128 位且不能含控制字符。';return;
            }
            if(password!==confirm.value){error.textContent='两次输入的密码不一致。';return;}
            pwd.value='';confirm.value='';ui.hideModal();
            mutate(function(){return user?resetPassword(user.id,password):createUser(name,password);});
          }},['保存'])
        ])
      );
      ui.showModal(user?'重置密码':'新增小雅账号',children);
    }
    const add=E('button',{'class':'cbi-button cbi-button-add','type':'button','click':function(){if(!busy)passwordDialog(null);}},['新增账号']);
    const reload=E('button',{'class':'cbi-button','type':'button','click':function(){if(!busy)refresh();}},['刷新']);
    draw(data);
    return E('div',{'class':'cbi-map'},[
      E('h2',{},['小雅账号管理']),
      E('div',{'class':'cbi-map-descr'},['管理小雅原生登录用户。新增账号共享资源库，并拥有只读 WebDAV 权限。']),
      E('div',{'class':'cbi-section'},[
        E('div',{'class':'cbi-section-create'},[add,' ',reload]),
        tableHost
      ]),
      E('p',{'class':'cbi-value-description'},['禁用不会立即撤销已签发的直链；重新启用时旧会话仍可能有效。内置 admin、guest、dav 及绑定外部身份或双重验证的账号不允许在此修改。'])
    ]);
  },
  handleSaveApply:null,
  handleSave:null,
  handleReset:null
});
