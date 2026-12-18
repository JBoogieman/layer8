# Battery health lab launchers (DEV01)

Copy `lab\` to `C:\Users\administrator\source\layer8-battery-health`. The layer8 repo on DEV01 must be on
`feature/battery-health`, clean (the launchers check). Nothing here changes the site except 3 (reports, asks y/n).

1. **Lint and build:** query lint with self test, rebuild, check the .rdl files match the commit.
2. **Battery schema:** the battery views and functions in CM_LAB with columns and row counts. Run once now
   (expect only the stock BATTERY and PORTABLE_BATTERY objects, in dbo and SCCM_Ext), then again after Justin imports `Reports\Inventory\Battery-Health.mof`
   (Administration > Client Settings > Default Client Settings > Hardware Inventory > Set Classes > Import). The
   second run shows fn_rbac_GS_CUSTOM_BATTERY_HEALTH_STATIC0, _FULL_CHARGE0, _CYCLES0 and v_HS_CUSTOM_BATTERY_HEALTH_FULL_CHARGE0 (lab, Dec 18), or
   the queries need the names it shows.
3. **Deploy reports:** all Layer8 reports to ConfigMgr_LAB/Layer8 (asks y/n).
4. **Render test:** as Justin and l8analyst. Battery health has 0 laptops in the lab (all VMs): INFO, not FAIL.
5. **Time queries:** CM_LAB timings, battery queries included, on both branches of the query (before and after
   the import).
6. **Build unbranded pack:** 14 reports, MOF included, word check.

The console menu entry (Layer8 > Reports > Battery health on a collection) needs a test build and the full
regression, the usual way.
