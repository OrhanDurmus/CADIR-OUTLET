revoke all on function private.is_business_admin_for_rejected_dispositions() from public, anon;
revoke all on function private.has_business_staff_permission(text) from public, anon;
revoke all on function private.staff_can_view_shipment(uuid) from public, anon;
grant execute on function private.is_business_admin_for_rejected_dispositions() to authenticated;
grant execute on function private.has_business_staff_permission(text) to authenticated;
grant execute on function private.staff_can_view_shipment(uuid) to authenticated;
