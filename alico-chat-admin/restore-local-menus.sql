-- 仅用于本地 admin_local。存在历史角色关联时停止，避免恢复旧授权。
START TRANSACTION;
SET @ready = DATABASE() = 'admin_local'
  AND NOT EXISTS (SELECT 1 FROM t_role_menu WHERE menu_id IN
    (45,76,97,98,99,100,101,102,103,104,147,168,169,170,171,201,202,218,85))
  AND (SELECT COUNT(*) FROM t_menu WHERE
    (menu_id=45 AND menu_name='部门员工') OR
    (menu_id=76 AND component='/system/employee/role/index.vue') OR
    (menu_id=147 AND component='/support/help-doc/management/help-doc-manage-list.vue') OR
    (menu_id=218 AND menu_name='文档中心') OR
    (menu_id=85 AND component='/support/demonstration/index.vue') OR
    (parent_id=76 AND menu_id BETWEEN 97 AND 104 AND api_perms LIKE 'system:role:%') OR
    (parent_id=147 AND menu_id IN (168,169,170,171,201,202) AND api_perms LIKE 'support:helpDoc%')) = 19;
UPDATE t_menu SET deleted_flag=0 WHERE @ready AND menu_id IN
  (45,76,97,98,99,100,101,102,103,104,147,168,169,170,171,201,202,218);
UPDATE t_menu SET parent_id=50 WHERE @ready AND menu_id=85 AND parent_id=84
  AND EXISTS (SELECT 1 FROM (SELECT COUNT(*) AS n FROM t_menu WHERE menu_id=50 AND menu_name='系统设置' AND deleted_flag=0) AS s WHERE n=1);
SELECT @ready AS matched;
COMMIT;
