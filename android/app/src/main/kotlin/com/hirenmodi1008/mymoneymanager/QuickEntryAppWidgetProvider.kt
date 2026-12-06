package com.hirenmodi1008.mymoneymanager

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/**
 * Compact launcher widget. It never reads financial data or writes transactions.
 * Each action opens the authenticated app's existing transaction-entry screen.
 */
class QuickEntryAppWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.quick_entry_widget)
            views.setOnClickPendingIntent(
                R.id.quick_entry_income,
                createPendingIntent(context, "income", appWidgetId * 10 + 1)
            )
            views.setOnClickPendingIntent(
                R.id.quick_entry_expense,
                createPendingIntent(context, "expense", appWidgetId * 10 + 2)
            )
            views.setOnClickPendingIntent(
                R.id.quick_entry_transfer,
                createPendingIntent(context, "transfer", appWidgetId * 10 + 3)
            )
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    private fun createPendingIntent(
        context: Context,
        kind: String,
        requestCode: Int
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = ACTION_QUICK_ENTRY
            putExtra(EXTRA_QUICK_ENTRY_KIND, kind)
            addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    companion object {
        const val ACTION_QUICK_ENTRY = "com.hirenmodi1008.mymoneymanager.QUICK_ENTRY"
        const val EXTRA_QUICK_ENTRY_KIND = "quick_entry_kind"
        const val EXTRA_QUICK_ENTRY_ROUTE = "quick_entry_route"
    }
}
