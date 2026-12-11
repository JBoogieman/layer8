/*
Purpose:    Turns the signed-in user's Windows SIDs into ConfigMgr admin IDs for every fn_rbac_* call.
            Every Layer8 report has this dataset; its result fills the internal UserSIDs parameter.
Parameters: @UserTokenSIDs  filled by SrsResources.UserIdentity.GetUserSIDs(User!UserID)
SSMS:       not needed there; use @UserSIDs = 'disabled' instead (see STYLE.md).
Times:      none
Tier:       default
*/
SELECT dbo.fn_rbac_GetAdminIDsfromUserSIDs(@UserTokenSIDs) AS UserSIDs
