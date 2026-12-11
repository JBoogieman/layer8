using Microsoft.ConfigurationManagement.AdminConsole;
using Microsoft.ConfigurationManagement.AdminConsole.Common;
using Microsoft.ConfigurationManagement.AdminConsole.DialogFramework;
using Microsoft.ConfigurationManagement.ManagementProvider;
using System;
using System.ComponentModel;
using System.Windows.Forms;
using System.Diagnostics;
using System.Collections.Generic;
using System.Drawing;
using System.Globalization;

namespace Layer8.Device.PropertiesDialog
{
    public partial class ResultMaintenanceWindowsControl : SmsPageControl
    {
        private SmsBackgroundWorker backgroundWorker;

        public ResultMaintenanceWindowsControl(SmsPageData pageData)
          : base(pageData)
        {
            InitializeComponent();

            buttonRefresh.Image = new Icon(Properties.Resources.reload, new Size(16, 16)).ToBitmap();

            Title = "Maintenance Windows";
            // The console's own sort compares the text, so dates sorted by weekday name (issue #3).
            windowsSorting = new ListSorting(listViewWindows);
            upcomingSorting = new ListSorting(listViewUpcomingWindows);
        }

        private readonly ListSorting windowsSorting;
        private readonly ListSorting upcomingSorting;

        public override void InitializePageControl()
        {
            base.InitializePageControl();

            Initialized = true;
        }

        private void ButtonSURefresh_Click(object sender, EventArgs e)
        {
            listViewWindows.UpdateColumnWidth(columnHeaderWindows);
            listViewWindows.Items.Clear();
            listViewWindows.IsLoading = true;
            listViewUpcomingWindows.UpdateColumnWidth(columnHeaderUpcomingTime);
            listViewUpcomingWindows.Items.Clear();
            listViewUpcomingWindows.IsLoading = true;

            string query = string.Format("SELECT SMS_Collection.* FROM SMS_FullCollectionMembership, SMS_Collection where ResourceID = '{0}' and ServiceWindowsCount > 0 and SMS_FullCollectionMembership.CollectionID = SMS_Collection.CollectionID", PropertyManager["ResourceID"].IntegerValue);

            backgroundWorker = new SmsBackgroundWorker();
            backgroundWorker.QueryProcessorCompleted += new EventHandler<RunWorkerCompletedEventArgs>(BackgroundWorker_RunWorkerCompleted);
            backgroundWorker.QueryProcessorObjectsReady += new EventHandler<QueryProcessorObjectsEventArgs>(BackgroundWorker_QueryProcessorObjectsReady);
            ConnectionManagerBase.SmsTraceSource.TraceEvent(TraceEventType.Information, 1, "InitializePageControl");
            UseWaitCursor = true;
            QueryProcessor.ProcessQuery(backgroundWorker, query);
        }

        private void BackgroundWorker_QueryProcessorObjectsReady(object sender, QueryProcessorObjectsEventArgs e)
        {
            if (e.ResultObjects == null)
                return;

            foreach (IResultObject resultObject in e.ResultObjects)
            {
                IResultObject collectionSettings = ConnectionManager.GetInstance("SMS_CollectionSettings.CollectionID='" + resultObject["CollectionID"].StringValue + "'");
                collectionSettings.Get();

                foreach (IResultObject arrayItem in collectionSettings.GetArrayItems("ServiceWindows"))
                {
                    if (arrayItem["IsEnabled"].BooleanValue)
                    {
                        listViewWindows.Items.Add(new ListViewItem()
                        {
                            Text = arrayItem["Name"].StringValue,
                            SubItems = {
                                resultObject["Name"].StringValue,
                                GetServiceWindowType((ServiceWindowTypesControl.ServiceWindowTypes) arrayItem["ServiceWindowType"].IntegerValue)
                            }
                        });

                        List<IResultObject> resultObjectList = ResultObjectHelpers.ScheduleReadFromString(ConnectionManager, arrayItem["ServiceWindowSchedules"].StringValue);
                        IResultObject schedule = resultObjectList[0];

                        TimeSpan interval = new TimeSpan(Number(schedule, "DaySpan"), Number(schedule, "HourSpan"), Number(schedule, "MinuteSpan"), 0);
                        DateTime? next = NextStart(arrayItem["RecurrenceType"].IntegerValue, schedule["StartTime"].DateTimeValue, DateTime.Now,
                            interval, Number(schedule, "Day"), Number(schedule, "ForNumberOfWeeks"),
                            Number(schedule, "WeekOrder"), Number(schedule, "MonthDay"), Number(schedule, "ForNumberOfMonths"));

                        ListViewItem upcoming = new ListViewItem()
                        {
                            Text = next.HasValue ? next.Value.ToString("f", CultureInfo.CurrentCulture) : "None ahead",
                            SubItems = {
                                arrayItem["Name"].StringValue,
                            }
                        };
                        // Sorted by the time itself (ListSorting), not the text; a window with none ahead goes last.
                        upcoming.Tag = next ?? DateTime.MaxValue;
                        upcoming.SubItems[0].Tag = next ?? DateTime.MaxValue;
                        listViewUpcomingWindows.Items.Add(upcoming);
                    }
                }
            }
        }

        private void BackgroundWorker_RunWorkerCompleted(object sender, RunWorkerCompletedEventArgs e)
        {
            try
            {
                if (e.Error != null)
                    SccmExceptionDialog.ShowDialog(this, e.Error, "Error");
            }
            finally
            {
                if (sender as SmsBackgroundWorker == backgroundWorker)
                {
                    backgroundWorker.Dispose();
                    backgroundWorker = null;
                    UseWaitCursor = false;
                    listViewWindows.IsLoading = false;
                    listViewUpcomingWindows.IsLoading = false;
                    listViewWindows.UpdateColumnWidth(columnHeaderWindows);
                    listViewUpcomingWindows.UpdateColumnWidth(columnHeaderUpcomingTime);
                    windowsSorting.Apply();
                    upcomingSorting.Apply();
                }
            }
        }

        private void ListView_CopyKeyEvent(object sender, EventArgs e)
        {
            Utility.CopyToClipboard((ListView)sender);
        }

        /// <summary>A schedule token's number, or 0 when the token doesn't have it (a daily token has no Day).</summary>
        private static int Number(IResultObject schedule, string name)
        {
            return schedule.PropertyList.ContainsKey(name) ? schedule[name].IntegerValue : 0;
        }

        /// <summary>
        /// When a maintenance window next starts after now, from its schedule token, or null when it won't again (a
        /// one-off window in the past) or the token makes no sense. Recurrence types as ConfigMgr numbers them: 1 none,
        /// 2 every interval (days, hours, minutes), 3 weekly (Day 1 = Sunday, every ForNumberOfWeeks weeks), 4 monthly by weekday
        /// (WeekOrder 1 to 4, 0 = last), 5 monthly by date (MonthDay, 0 = last day), every ForNumberOfMonths months.
        /// Counted from the schedule's own start, so "every 2 weeks" lands on the right week. The old code started
        /// from today, showed dates already gone this month, and threw for "last week of the month".
        /// </summary>
        internal static DateTime? NextStart(int recurrence, DateTime start, DateTime now, TimeSpan interval, int day, int everyWeeks, int weekOrder, int monthDay, int everyMonths)
        {
            if (recurrence == 1) return start > now ? start : (DateTime?)null;
            if (recurrence == 2)
            {
                // Every DaySpan days, HourSpan hours and MinuteSpan minutes (the old code only knew days, and looped
                // forever on an hourly window).
                if (interval.Ticks <= 0) return null;
                if (start > now) return start;
                long periods = (now - start).Ticks / interval.Ticks + 1;
                return start.AddTicks(periods * interval.Ticks);
            }

            // Weekly and monthly: walk forward a day at a time from the later of start and now, for up to 13 months.
            if (recurrence == 3 && (day < 1 || day > 7 || everyWeeks < 1)) return null;
            if ((recurrence == 4 || recurrence == 5) && everyMonths < 1) return null;
            if (recurrence == 4 && (day < 1 || day > 7 || weekOrder < 0 || weekOrder > 4)) return null;
            if (recurrence == 5 && (monthDay < 0 || monthDay > 31)) return null;
            if (recurrence < 3 || recurrence > 5) return null;

            DateTime first = start.Date;
            if (recurrence == 3) while ((int)first.DayOfWeek != day - 1) first = first.AddDays(1);
            DateTime from = (start > now ? start : now).Date;
            for (DateTime date = from; date <= from.AddDays(400); date = date.AddDays(1))
            {
                DateTime candidate = date.Add(start.TimeOfDay);
                if (candidate <= now || candidate < start) continue;
                bool matches;
                if (recurrence == 3)
                {
                    matches = (int)date.DayOfWeek == day - 1 && ((date - first).Days / 7) % everyWeeks == 0;
                }
                else
                {
                    int months = (date.Year - start.Year) * 12 + date.Month - start.Month;
                    if (months % everyMonths != 0) continue;
                    int lastDay = DateTime.DaysInMonth(date.Year, date.Month);
                    if (recurrence == 5)
                    {
                        matches = date.Day == (monthDay == 0 ? lastDay : Math.Min(monthDay, lastDay));
                    }
                    else
                    {
                        bool weekday = (int)date.DayOfWeek == day - 1;
                        matches = weekday && (weekOrder == 0 ? date.Day + 7 > lastDay : (date.Day - 1) / 7 + 1 == weekOrder);
                    }
                }
                if (matches) return candidate;
            }
            return null;
        }

        private static string GetServiceWindowType(ServiceWindowTypesControl.ServiceWindowTypes serviceWindowTypeValue)
        {
            switch (serviceWindowTypeValue)
            {
                case ServiceWindowTypesControl.ServiceWindowTypes.General:
                    return "All deployments";
                case ServiceWindowTypesControl.ServiceWindowTypes.Updates:
                    return "Software updates";
                case ServiceWindowTypesControl.ServiceWindowTypes.OSD:
                    return "Task sequences";
                default:
                    return "";
            }
        }
    }
}
