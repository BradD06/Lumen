package io.github.bradd06.lumen

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.widget.RemoteViews
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/** Виджет «Продолжить слушать»: книга, сколько осталось и кнопка (lib/widget/). */
class LumenWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) draw(context, manager, id)
    }

    // Виджет растянули или повернули экран: другой размер — другие картинки и раскладка.
    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, options: Bundle
    ) = draw(context, manager, id)

    companion object {
        fun drawAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val name = ComponentName(context, LumenWidget::class.java)
            for (id in manager.getAppWidgetIds(name)) draw(context, manager, id)
        }

        private fun draw(context: Context, manager: AppWidgetManager, id: Int) {
            val options = manager.getAppWidgetOptions(id)
            // Ширина и высота, когда телефон стоит вертикально.
            val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 300)
                .coerceIn(110, 600)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 160)
                .coerceIn(90, 400)
            manager.updateAppWidget(id, WidgetDrawing(context, width, height).views())
        }
    }
}

/** Что приложение показало последним: слова в JSON и две картинки. Ключей и текста книг здесь нет. */
object WidgetStore {
    private fun folder(context: Context) = File(context.filesDir, "widget").apply { mkdirs() }

    fun state(context: Context): JSONObject = try {
        JSONObject(File(folder(context), "state.json").readText())
    } catch (_: Exception) {
        JSONObject()
    }

    fun save(context: Context, state: String, cover: ByteArray?, back: ByteArray?) {
        val folder = folder(context)
        cover?.let { File(folder, "cover.png").writeBytes(it) }
        back?.let { File(folder, "back.png").writeBytes(it) }
        File(folder, "state.json").writeText(state)
    }

    /** Приложение закрыто: кнопка должна его открыть, а не послать нажатие в пустоту. */
    fun asleep(context: Context) {
        val state = state(context).put("live", false).put("playing", false)
        File(folder(context), "state.json").writeText(state.toString())
    }

    fun picture(context: Context, name: String): Bitmap? =
        BitmapFactory.decodeFile(File(folder(context), "$name.png").path)
}

private class WidgetDrawing(val context: Context, val width: Int, val height: Int) {
    private val density = context.resources.displayMetrics.density
    private val state = WidgetStore.state(context)
    private val wide = width >= 230

    private fun px(dp: Float) = dp * density

    fun views(): RemoteViews {
        val kind = state.optString("kind", "empty")
        val cover = WidgetStore.picture(context, "cover")
        if (kind == "empty" || cover == null) return empty()

        val views = RemoteViews(
            context.packageName, if (wide) R.layout.widget_wide else R.layout.widget_small
        )
        val done = kind == "done"
        val playing = state.optBoolean("playing")
        views.setImageViewBitmap(R.id.widget_back, back())
        views.setImageViewBitmap(R.id.widget_cover, cover(cover, state.optDouble("done", 0.0)))
        views.setTextViewText(
            R.id.widget_left, state.optString(if (wide) "left" else "short")
        )
        if (wide) {
            views.setTextViewText(R.id.widget_title, state.optString("title"))
            views.setTextViewText(R.id.widget_line, state.optString("line"))
        }

        views.setImageViewResource(
            R.id.widget_icon,
            when {
                done -> R.drawable.widget_next
                playing -> R.drawable.widget_pause
                else -> R.drawable.widget_play
            }
        )
        views.setContentDescription(
            R.id.widget_button,
            when {
                done -> "Что послушать дальше"
                playing -> "Пауза"
                else -> "Слушать «${state.optString("title")}»"
            }
        )
        tint(views, state.optInt("light", LIGHT), state.optInt("dark", DARK))

        views.setOnClickPendingIntent(R.id.widget_root, open(if (done) "next" else "open"))
        views.setOnClickPendingIntent(
            R.id.widget_button,
            when {
                done -> open("next")
                state.optBoolean("live") -> tap()
                else -> open("toggle")
            }
        )
        return views
    }

    private fun empty() = RemoteViews(context.packageName, R.layout.widget_empty).apply {
        setOnClickPendingIntent(R.id.widget_root, open("add"))
    }

    /** Круг кнопки — в цвет обложки, свой для светлой и тёмной темы телефона. */
    private fun tint(views: RemoteViews, light: Int, dark: Int) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            views.setColorInt(R.id.widget_circle, "setColorFilter", light, dark)
        } else {
            val mode = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
            val night = mode == Configuration.UI_MODE_NIGHT_YES
            views.setInt(R.id.widget_circle, "setColorFilter", if (night) dark else light)
        }
    }

    // Приложение уже работает: нажатие уходит прямо в него, ничего не открывая.
    private fun tap(): PendingIntent = PendingIntent.getBroadcast(
        context, 0, Intent(context, WidgetTap::class.java), FLAGS
    )

    private fun open(command: String): PendingIntent = PendingIntent.getActivity(
        context, 0, WidgetLink.launch(context, command), FLAGS
    )

    /** Размытая обложка на весь виджет. Углы скругляем сами: до Android 12 система этого не делает. */
    private fun back(): Bitmap? {
        val source = WidgetStore.picture(context, "back") ?: return null
        val scale = min(1f, 700f / px(width.toFloat()))
        val w = (px(width.toFloat()) * scale).roundToInt()
        val h = (px(height.toFloat()) * scale).roundToInt()
        return rounded(source, w, h, px(CORNER) * scale)
    }

    private fun rounded(source: Bitmap, w: Int, h: Int, radius: Float): Bitmap {
        val result = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        Canvas(result).drawRoundRect(
            RectF(0f, 0f, w.toFloat(), h.toFloat()), radius, radius, fill(source, 0f, w, h)
        )
        return result
    }

    private fun fill(source: Bitmap, top: Float, w: Int, h: Int): Paint {
        val scale = max(w / source.width.toFloat(), h / source.height.toFloat())
        val shader = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
        shader.setLocalMatrix(Matrix().apply {
            setScale(scale, scale)
            postTranslate((w - source.width * scale) / 2, top + (h - source.height * scale) / 2)
        })
        return Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply {
            this.shader = shader
        }
    }

    /** Обложка с закладкой сверху: чем правее, тем дальше место; у дочитанной золотая с галочкой. */
    private fun cover(source: Bitmap, done: Double): Bitmap {
        val room = if (wide) height - 16 - 10 else min(height - 14 - 10, (width * .5f * 1.5f + 14).toInt())
        val finished = done >= 1
        val coverHeight = px((room - 14).toFloat()).roundToInt().coerceAtLeast(60)
        val coverWidth = (coverHeight / 1.5f).roundToInt()
        val tab = if (done <= 0) 0f else coverWidth * (if (finished) .24f else .19f)
        val tall = if (finished) tab * .85f else tab * .8f
        val top = px(14f)
        val result = Bitmap.createBitmap(
            coverWidth, coverHeight + top.roundToInt(), Bitmap.Config.ARGB_8888
        )
        result.density = context.resources.displayMetrics.densityDpi
        val canvas = Canvas(result)
        val radius = px(8f)
        if (tab > 0) {
            val left = radius + (coverWidth - tab - radius * 2) * min(done, 1.0).toFloat()
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            paint.color = if (finished) GOLD else state.optInt("dark", DARK)
            val box = RectF(left, top - min(tall, top), left + tab, top + radius)
            canvas.drawRoundRect(box, tab * .22f, tab * .22f, paint)
            if (finished) check(canvas, box.centerX(), (box.top + top) / 2, (top - box.top) * .3f)
        }
        canvas.drawRoundRect(
            RectF(0f, top, coverWidth.toFloat(), top + coverHeight), radius, radius,
            fill(source, top, coverWidth, coverHeight)
        )
        return result
    }

    private fun check(canvas: Canvas, x: Float, y: Float, u: Float) {
        val path = Path().apply {
            moveTo(x - u, y + u * .05f)
            lineTo(x - u * .25f, y + u * .75f)
            lineTo(x + u * 1.05f, y - u * .7f)
        }
        canvas.drawPath(path, Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = max(px(1.3f), u * .45f)
            strokeCap = Paint.Cap.ROUND
            strokeJoin = Paint.Join.ROUND
            color = 0xFF2A1E05.toInt()
        })
    }

    companion object {
        private const val CORNER = 28f
        private const val GOLD = 0xFFF0C35A.toInt()

        // Акцент без книги (lib/theme/graphite.dart).
        private const val DARK = 0xFFB4DDE8.toInt()
        private const val LIGHT = 0xFF1F5264.toInt()
        private const val FLAGS =
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    }
}

/** Кнопка виджета, пока приложение работает: пауза и продолжение без открытия. */
class WidgetTap : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (WidgetLink.send("toggle")) return
        // Система успела закрыть приложение: открыть его и слушать с того же места.
        WidgetStore.asleep(context)
        LumenWidget.drawAll(context)
        try {
            context.startActivity(WidgetLink.launch(context, "toggle"))
        } catch (error: Exception) {
            Log.w("LumenWidget", "Приложение не открылось, следующее нажатие откроет", error)
        }
    }
}

/** Канал между виджетом и приложением (lib/widget/widget_bridge.dart). */
object WidgetLink {
    private const val EXTRA = "lumen_widget"
    private var channel: MethodChannel? = null

    /** Приложение уже спросило первое нажатие: следующие слать сразу. */
    private var listening = false
    private var pending: String? = null

    /** Открыть приложение так же, как значком, но с нажатием виджета внутри. */
    fun launch(context: Context, command: String): Intent =
        (context.packageManager.getLaunchIntentForPackage(context.packageName)
            ?: Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            .setAction("$EXTRA.$command")
            .putExtra(EXTRA, command)

    /** Приложение открыли; [intent] — чем. */
    fun opened(intent: Intent?) {
        // Из списка недавних приходит старое нажатие: оно уже выполнено.
        if (intent == null || intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        val command = intent.getStringExtra(EXTRA) ?: return
        intent.removeExtra(EXTRA)
        if (!send(command)) pending = command
    }

    fun send(command: String): Boolean {
        val open = channel
        if (open == null || !listening) return false
        open.invokeMethod("command", command)
        return true
    }

    fun attach(context: Context, engine: FlutterEngine) {
        val app = context.applicationContext
        val open = MethodChannel(engine.dartExecutor.binaryMessenger, "lumen/widget")
        if (channel == null) listening = false
        channel = open
        open.setMethodCallHandler { call, result ->
            when (call.method) {
                "ready" -> {
                    listening = true
                    result.success(pending)
                    pending = null
                }
                "show" -> {
                    WidgetStore.save(
                        app,
                        call.argument<String>("state") ?: "{}",
                        call.argument<ByteArray>("cover"),
                        call.argument<ByteArray>("back")
                    )
                    LumenWidget.drawAll(app)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        engine.addEngineLifecycleListener(object : FlutterEngine.EngineLifecycleListener {
            override fun onPreEngineRestart() {
                listening = false
            }

            override fun onEngineWillDestroy() {
                if (channel !== open) return
                channel = null
                listening = false
                WidgetStore.asleep(app)
                LumenWidget.drawAll(app)
            }
        })
    }
}
