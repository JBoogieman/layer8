/*
Purpose:    Shared CTE, pasted in by "--#include ConsumerApps": Store apps that come with Windows or from the Store and
            that many organisations remove from work devices.
Parameters: none
SSMS:       Run a report's query, not this file: it's a CTE, not a whole SELECT.
Times:      none
Tier:       default
Notes:      Names as in the package name (ApplicationName0). A suggestion, not a verdict: the report says so.
*/
ConsumerApps AS (
    SELECT ca.AppName, ca.Label FROM (VALUES
        (N'Microsoft.BingNews', N'News'), (N'Microsoft.BingWeather', N'Weather'), (N'Microsoft.GamingApp', N'Xbox'),
        (N'Microsoft.XboxApp', N'Xbox Console Companion'), (N'Microsoft.XboxGamingOverlay', N'Xbox Game Bar'),
        (N'Microsoft.MicrosoftSolitaireCollection', N'Solitaire'), (N'Microsoft.ZuneVideo', N'Films and TV'),
        (N'Microsoft.SkypeApp', N'Skype'), (N'Microsoft.People', N'People'), (N'Microsoft.MixedReality.Portal', N'Mixed Reality Portal'),
        (N'Microsoft.WindowsFeedbackHub', N'Feedback Hub'), (N'MicrosoftTeams', N'Teams (personal)'), (N'Clipchamp.Clipchamp', N'Clipchamp'),
        (N'SpotifyAB.SpotifyMusic', N'Spotify'), (N'BytedancePte.Ltd.TikTok', N'TikTok'), (N'7EE7776C.LinkedInforWindows', N'LinkedIn'),
        (N'AmazonVideo.PrimeVideo', N'Prime Video'), (N'Disney.37853FC22B2CE', N'Disney+'), (N'4DF9E0F8.Netflix', N'Netflix'),
        (N'Facebook.Facebook', N'Facebook'), (N'Facebook.InstagramBeta', N'Instagram'), (N'king.com.CandyCrushSaga', N'Candy Crush Saga'),
        (N'king.com.CandyCrushSodaSaga', N'Candy Crush Soda Saga')
    ) AS ca (AppName, Label)
)
