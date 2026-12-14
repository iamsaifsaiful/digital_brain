package com.iamsaifsaiful.digital_brain

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews

/**
 * Home-screen widget: today's date, the Bangla date, the next few
 * reminders and to-dos, and a mic that opens the assistant listening.
 * The app writes the lines (see MainActivity "widget"); this only shows them.
 * A to-do's ✓ ticks it here at once (owner, 14 Dec); the app takes the
 * ticks the next time it opens (MainActivity "widgetDone").
 */
class TodayWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, views(context))
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == DONE) {
            val id = intent.getStringExtra("id") ?: ""
            if (id.isNotEmpty()) {
                val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                val done = (p.getString("done", "") ?: "").split('\n').filter { it.isNotEmpty() }.toMutableList()
                if (id !in done) done.add(id)
                val rows = (p.getString("rows", "") ?: "").split('\n').filter { it.isNotEmpty() && it.substringBefore(SEP) != id }
                p.edit().putString("done", done.joinToString("\n")).putString("rows", rows.joinToString("\n")).apply()
                refresh(context)
            }
            return
        }
        super.onReceive(context, intent)
    }

    companion object {
        const val PREFS = "my_assistant_widget"
        const val VOICE = "com.iamsaifsaiful.digital_brain.VOICE"
        const val DONE = "com.iamsaifsaiful.digital_brain.WIDGET_DONE"
        /** Between a row's id and its words in "rows" (one row a line). */
        const val SEP = '\u001F'
        private val ROWS = intArrayOf(R.id.widget_row0, R.id.widget_row1, R.id.widget_row2)
        private val TEXTS = intArrayOf(R.id.widget_row0_text, R.id.widget_row1_text, R.id.widget_row2_text)
        private val TICKS = intArrayOf(R.id.widget_row0_tick, R.id.widget_row1_tick, R.id.widget_row2_tick)

        /** The ticks made on the widget since the app last asked; cleared. */
        fun takeDone(context: Context): List<String> {
            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val done = (p.getString("done", "") ?: "").split('\n').filter { it.isNotEmpty() }
            if (done.isNotEmpty()) p.edit().remove("done").apply()
            return done
        }

        fun views(context: Context): RemoteViews {
            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val v = RemoteViews(context.packageName, R.layout.widget_today)
            v.setTextViewText(R.id.widget_date, p.getString("date", "My Assistant"))
            v.setTextViewText(R.id.widget_bangla, p.getString("bangla", ""))
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            // Rows (id + words) when the app sent them; the plain lines otherwise
            // (an older app, or nothing today).
            val rows = (p.getString("rows", "") ?: "").split('\n').filter { it.isNotEmpty() }.take(ROWS.size)
            for (i in ROWS.indices) {
                val row = rows.getOrNull(i)
                if (row == null) {
                    v.setViewVisibility(ROWS[i], View.GONE)
                    continue
                }
                val id = row.substringBefore(SEP, "")
                v.setViewVisibility(ROWS[i], View.VISIBLE)
                v.setTextViewText(TEXTS[i], row.substringAfter(SEP))
                if (id.isEmpty()) {
                    v.setViewVisibility(TICKS[i], View.GONE)
                } else {
                    v.setViewVisibility(TICKS[i], View.VISIBLE)
                    val tick = Intent(context, TodayWidget::class.java).setAction(DONE).putExtra("id", id)
                    v.setOnClickPendingIntent(TICKS[i], PendingIntent.getBroadcast(context, 100 + id.hashCode(), tick, flags))
                }
            }
            if (rows.isEmpty()) {
                v.setViewVisibility(R.id.widget_lines, View.VISIBLE)
                v.setTextViewText(R.id.widget_lines, p.getString("lines", "মাইক চাপুন, তারপর বলুন"))
            } else {
                v.setViewVisibility(R.id.widget_lines, View.GONE)
            }
            val open = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            v.setOnClickPendingIntent(R.id.widget_body, PendingIntent.getActivity(context, 1, open, flags))
            val voice = Intent(context, MainActivity::class.java).setAction(VOICE)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            v.setOnClickPendingIntent(R.id.widget_mic, PendingIntent.getActivity(context, 2, voice, flags))
            return v
        }

        fun refresh(context: Context) {
            val m = AppWidgetManager.getInstance(context)
            val ids = m.getAppWidgetIds(ComponentName(context, TodayWidget::class.java))
            for (id in ids) m.updateAppWidget(id, views(context))
        }
    }
}
