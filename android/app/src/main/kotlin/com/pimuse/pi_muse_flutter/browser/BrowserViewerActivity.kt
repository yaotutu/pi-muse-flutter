package com.pimuse.pi_muse_flutter.browser

import android.app.Activity
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import com.pimuse.pi_muse_flutter.R

/** 承载当前连接的 Pi Muse 操控页，远端网页仍由服务端 Chrome 打开。 */
class BrowserViewerActivity : Activity() {
    private var viewer: WebView? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val launch = intent.data
        // 一次性票据不得在进程恢复时重放，返回聊天可重新申请。
        if (savedInstanceState != null || launch == null) {
            finish()
            return
        }

        WindowCompat.setDecorFitsSystemWindows(window, false)
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            addView(Button(context).apply {
                setText(R.string.browser_back_to_chat)
                setOnClickListener { finish() }
            })
        }
        ViewCompat.setOnApplyWindowInsetsListener(layout) { view, insets ->
            val padding = insets.getInsets(
                WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout() or
                    WindowInsetsCompat.Type.ime(),
            )
            view.setPadding(padding.left, padding.top, padding.right, padding.bottom)
            insets
        }
        val error = TextView(this).apply {
            setText(R.string.browser_viewer_load_failed)
            visibility = View.GONE
        }
        layout.addView(error)
        val web = WebView(this)
        viewer = web
        layout.addView(web, LinearLayout.LayoutParams(-1, 0, 1f))
        setContentView(layout)
        web.settings.apply {
            javaScriptEnabled = true
            allowFileAccess = false
            allowContentAccess = false
        }
        web.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean =
                !isViewerPage(launch, request.url) || !request.isForMainFrame

            override fun onReceivedError(view: WebView, request: WebResourceRequest, failure: WebResourceError) {
                if (request.isForMainFrame) showLoadError()
            }

            override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, response: WebResourceResponse) {
                if (request.isForMainFrame) showLoadError()
            }

            private fun showLoadError() {
                web.visibility = View.GONE
                error.visibility = View.VISIBLE
            }
        }
        web.loadUrl(launch.toString())
    }

    override fun onDestroy() {
        viewer?.let { web ->
            (web.parent as? LinearLayout)?.removeView(web)
            web.destroy()
        }
        viewer = null
        super.onDestroy()
    }
}

private fun isViewerPage(launch: Uri, target: Uri): Boolean =
    target.scheme == launch.scheme && target.encodedAuthority == launch.encodedAuthority &&
        target.encodedPath == "/browser" && target.encodedQuery == null
