/*
Purpose:    USB devices and printers on the valid client devices in the collection, one row per item: on how many
            devices. With @Item set, only items whose name, maker or port contains it; blank lists the 300 on the most.
Parameters: @UserSIDs, @CollID, @Item (part of a name, may be blank), @Show (Useful or All)
SSMS:       DECLARE @UserSIDs nvarchar(max) = 'disabled', @CollID nvarchar(8) = N'SMS00001', @Item nvarchar(200) = N'', @Show nvarchar(10) = N'Useful';
Times:      none
Tier:       extra (the USB Device and Printer Device classes are in every site's inventory list but off by default: tick
            them in Default Client Settings > Hardware Inventory > Set Classes. No collector)
Notes:      USB devices from Win32_USBDevice, printers from Win32_Printer, both as they were when hardware inventory ran:
            a memory stick plugged in for an hour is only seen if inventory ran in that hour. Inventory runs as the
            system, so printers a user added for themselves (shared network printers) can be missing. A printer is
            named by its driver, so the same model counts once whatever people call the queue. Hubs, plain keyboard and
            mouse entries and Windows' own print-to-file printers are hidden unless @Show is All.
Speed:      Members first, then each class's rows for those members into a temp table, then grouped.
*/
SET NOCOUNT ON;
DROP TABLE IF EXISTS #Members, #Usb, #Printers, #Items;

SELECT sys.ResourceID, sys.Name0 AS Device
INTO #Members
FROM dbo.fn_rbac_FullCollectionMembership(@UserSIDs) AS fcm
INNER JOIN dbo.fn_rbac_R_System(@UserSIDs) AS sys
    ON sys.ResourceID = fcm.ResourceID
WHERE fcm.CollectionID = @CollID
  AND sys.Client0 = 1
  AND ISNULL(sys.Obsolete0, 0) = 0
  AND ISNULL(sys.Decommissioned0, 0) = 0
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));
CREATE CLUSTERED INDEX IX_Members ON #Members (ResourceID);

SELECT x.ResourceID, ISNULL(NULLIF(LTRIM(RTRIM(x.Name0)), N''), ISNULL(x.Description0, N'(no name)')) AS Name, ISNULL(x.Manufacturer0, N'') AS Maker,
       ISNULL(x.Service0, N'') AS Service, x.TimeStamp
INTO #Usb
FROM dbo.fn_rbac_GS_USB_DEVICE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

SELECT x.ResourceID, ISNULL(x.Name0, N'') AS QueueName, ISNULL(NULLIF(LTRIM(RTRIM(x.DriverName0)), N''), ISNULL(x.Name0, N'(no name)')) AS DriverName,
       ISNULL(x.PortName0, N'') AS PortName, x.TimeStamp
INTO #Printers
FROM dbo.fn_rbac_GS_PRINTER_DEVICE(@UserSIDs) AS x
WHERE x.ResourceID IN (SELECT m.ResourceID FROM #Members AS m)
OPTION (USE HINT('FORCE_DEFAULT_CARDINALITY_ESTIMATION'));

SELECT i.ResourceID, i.Kind, i.Item, i.Maker, i.Detail, i.TimeStamp
INTO #Items
FROM (
    SELECT u.ResourceID, CASE WHEN u.Service IN (N'USBSTOR', N'UASPStor') THEN N'USB storage' ELSE N'USB device' END AS Kind,
           u.Name AS Item, u.Maker, N'' AS Detail, u.TimeStamp,
           CASE WHEN u.Name LIKE N'%Hub%' OR u.Name IN (N'USB Composite Device', N'USB Input Device', N'Unknown USB Device') THEN 1 ELSE 0 END AS IsPlain
    FROM #Usb AS u
    UNION ALL
    SELECT p.ResourceID, N'Printer', p.DriverName, N'', CONCAT(p.QueueName, CASE WHEN p.PortName <> N'' THEN CONCAT(N' (', p.PortName, N')') ELSE N'' END), p.TimeStamp,
           CASE WHEN p.DriverName IN (N'Microsoft Print To PDF', N'Remote Desktop Easy Print', N'Microsoft Shared Fax Driver', N'Microsoft Virtual Print Class Driver',
                                      N'Microsoft Software Printer Driver') OR p.DriverName LIKE N'Microsoft XPS%' OR p.DriverName LIKE N'Send to%OneNote%' THEN 1 ELSE 0 END
    FROM #Printers AS p
) AS i
WHERE i.IsPlain = 0 OR @Show = N'All';

WITH pat AS (
    SELECT LTRIM(RTRIM(ISNULL(@Item, N''))) AS Typed,
           -- A name in double quotes, as a click fills it in, means exactly that name; anything else, any part of it.
           CASE WHEN LTRIM(RTRIM(ISNULL(@Item, N''))) LIKE N'"_%"' THEN REPLACE(REPLACE(REPLACE(REPLACE(SUBSTRING(LTRIM(RTRIM(ISNULL(@Item, N''))), 2, LEN(LTRIM(RTRIM(ISNULL(@Item, N'')))) - 2), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![')
                ELSE N'%' + REPLACE(REPLACE(REPLACE(REPLACE(LTRIM(RTRIM(ISNULL(@Item, N''))), N'!', N'!!'), N'%', N'!%'), N'_', N'!_'), N'[', N'![') + N'%' END AS Pattern
),
Totals AS (
    SELECT (SELECT COUNT(*) FROM #Members) AS Devices,
           (SELECT COUNT(DISTINCT u.ResourceID) FROM #Usb AS u) AS WithUsb,
           (SELECT COUNT(DISTINCT p.ResourceID) FROM #Printers AS p) AS WithPrinter,
           (SELECT COUNT(DISTINCT i.ResourceID) FROM #Items AS i WHERE i.Kind = N'USB storage') AS WithStorage
),
Grouped AS (
    SELECT TOP (300) i.Kind, i.Item, MAX(i.Maker) AS Maker, COUNT(DISTINCT i.ResourceID) AS Devices
    FROM #Items AS i
    CROSS JOIN pat
    WHERE (pat.Typed = N'' OR i.Item LIKE pat.Pattern ESCAPE N'!' OR (LEFT(pat.Typed, 1) <> N'"' AND i.Maker LIKE pat.Pattern ESCAPE N'!') OR (LEFT(pat.Typed, 1) <> N'"' AND i.Detail LIKE pat.Pattern ESCAPE N'!'))
    GROUP BY i.Kind, i.Item
    ORDER BY COUNT(DISTINCT i.ResourceID) DESC, i.Kind, i.Item
)
SELECT g.Kind, g.Item, g.Maker, g.Devices,
    t.Devices AS AllDevices, t.WithUsb, t.WithPrinter, t.WithStorage
FROM Totals AS t
LEFT JOIN Grouped AS g ON 1 = 1
ORDER BY CASE g.Kind WHEN N'USB storage' THEN 0 WHEN N'Printer' THEN 1 ELSE 2 END, g.Devices DESC, g.Item;

DROP TABLE IF EXISTS #Members, #Usb, #Printers, #Items;
