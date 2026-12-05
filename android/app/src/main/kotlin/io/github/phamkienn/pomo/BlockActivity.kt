package io.github.phamkienn.pomo

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.Button
import android.widget.Chronometer
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import android.window.OnBackInvokedDispatcher

/**
 * Covers an app on the block list during a focus: the tomato, what is
 * blocked, the time left, "Quay lại tập trung" (back to Pomo) and "Về màn
 * hình chính" (home). Back also goes home, never into the blocked app.
 */
class BlockActivity : Activity() {
    companion object {
        private const val EXTRA_PACKAGE = "package"

        fun show(context: Context, blockedPackage: String, session: BlockerStore.Session) {
            val intent = Intent(context, BlockActivity::class.java)
                .putExtra(EXTRA_PACKAGE, blockedPackage)
                .addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_NO_ANIMATION,
                )
            context.startActivity(intent)
        }
    }

    private lateinit var appLine: TextView
    private lateinit var titleLine: TextView
    private lateinit var countdown: Chronometer
    private lateinit var pausedLine: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(buildLayout())
        if (Build.VERSION.SDK_INT >= 33) {
            onBackInvokedDispatcher.registerOnBackInvokedCallback(
                OnBackInvokedDispatcher.PRIORITY_DEFAULT,
            ) { goHome() }
        }
        bind(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        bind(intent)
    }

    @Deprecated("Android 12 and older")
    @Suppress("DEPRECATION")
    override fun onBackPressed() {
        goHome()
    }

    private fun bind(intent: Intent) {
        val session = BlockerStore.active(this)
        if (session == null) {
            // The focus ended in the meantime: nothing to block.
            finish()
            return
        }
        val pkg = intent.getStringExtra(EXTRA_PACKAGE)
        appLine.text = "${labelOf(pkg)} đang bị chặn"
        titleLine.text = session.title
        val endsAt = session.endsAtMs
        if (session.paused || endsAt == null) {
            countdown.stop()
            countdown.visibility = View.GONE
            pausedLine.visibility = View.VISIBLE
        } else {
            pausedLine.visibility = View.GONE
            countdown.visibility = View.VISIBLE
            countdown.base =
                SystemClock.elapsedRealtime() + (endsAt - System.currentTimeMillis())
            countdown.start()
        }
    }

    private fun labelOf(pkg: String?): String {
        if (pkg == null) return "App này"
        return try {
            val info = packageManager.getApplicationInfo(pkg, 0)
            packageManager.getApplicationLabel(info).toString()
        } catch (e: PackageManager.NameNotFoundException) {
            "App này"
        }
    }

    private fun backToPomo() {
        startActivity(
            Intent(this, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT),
        )
        finish()
    }

    private fun goHome() {
        startActivity(
            Intent(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_HOME)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        finish()
    }

    // The screen, in the app's colors (lib/theme/tokens.dart). -------------

    private val dark: Boolean
        get() = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES

    private fun dp(v: Float) =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics)

    private fun buildLayout(): View {
        val ink = if (dark) 0xFFF3ECE6.toInt() else 0xFF5E534A.toInt()
        val faint = if (dark) 0xFFA9A1B0.toInt() else 0xFF9A918A.toInt()
        val button = if (dark) 0xFFF3ECE6.toInt() else 0xFF5D5349.toInt()
        val onButton = if (dark) 0xFF2A2533.toInt() else Color.WHITE
        val top = if (dark) 0xFF2A2533.toInt() else 0xFFFFEFDF.toInt()
        val bottom = if (dark) 0xFF1E1E2A.toInt() else Color.WHITE

        fun text(sizeSp: Float, color: Int, bold: Boolean) = TextView(this).apply {
            setTextSize(TypedValue.COMPLEX_UNIT_SP, sizeSp)
            setTextColor(color)
            gravity = Gravity.CENTER
            if (bold) typeface = Typeface.DEFAULT_BOLD
        }

        val tomato = ImageView(this).apply {
            setImageResource(R.mipmap.ic_launcher_foreground)
            contentDescription = null
        }
        appLine = text(24f, ink, true)
        titleLine = text(17f, faint, true).apply { setPadding(0, dp(6f).toInt(), 0, 0) }
        countdown = Chronometer(this).apply {
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 56f)
            setTextColor(ink)
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            gravity = Gravity.CENTER
            if (Build.VERSION.SDK_INT >= 24) isCountDown = true
            setOnChronometerTickListener {
                if (BlockerStore.active(this@BlockActivity) == null) {
                    stop()
                    finish()
                }
            }
        }
        pausedLine = text(20f, ink, true).apply {
            text = "Đang tạm dừng"
            visibility = View.GONE
        }
        val back = Button(this).apply {
            text = "Quay lại tập trung"
            isAllCaps = false
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f)
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(onButton)
            background = GradientDrawable().apply {
                cornerRadius = dp(28f)
                setColor(button)
            }
            minHeight = dp(56f).toInt()
            setPadding(dp(32f).toInt(), 0, dp(32f).toInt(), 0)
            stateListAnimator = null
            setOnClickListener { backToPomo() }
        }
        val home = Button(this).apply {
            text = "Về màn hình chính"
            isAllCaps = false
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(faint)
            background = null
            stateListAnimator = null
            setOnClickListener { goHome() }
        }
        val note = text(14f, faint, false).apply {
            text = "Pomo chặn app này cho đến hết phiên tập trung."
            setPadding(dp(32f).toInt(), dp(8f).toInt(), dp(32f).toInt(), 0)
        }

        return LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(top, bottom),
            )
            setPadding(dp(24f).toInt(), dp(24f).toInt(), dp(24f).toInt(), dp(24f).toInt())
            val size = dp(168f).toInt()
            addView(tomato, LinearLayout.LayoutParams(size, size))
            addView(appLine, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            addView(titleLine, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            addView(
                countdown,
                LinearLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT).apply {
                    topMargin = dp(12f).toInt()
                },
            )
            addView(
                pausedLine,
                LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
                    topMargin = dp(20f).toInt()
                },
            )
            addView(note, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            addView(
                back,
                LinearLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT).apply {
                    topMargin = dp(32f).toInt()
                },
            )
            addView(
                home,
                LinearLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT).apply {
                    topMargin = dp(8f).toInt()
                },
            )
        }
    }
}
