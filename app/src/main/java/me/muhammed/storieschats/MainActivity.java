package me.muhammed.storieschats;

import android.Manifest;
import android.app.AlertDialog;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.view.View;
import android.webkit.CookieManager;
import android.webkit.PermissionRequest;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;

import androidx.activity.ComponentActivity;
import androidx.activity.EdgeToEdge;
import androidx.activity.OnBackPressedCallback;
import androidx.activity.result.ActivityResultLauncher;
import androidx.activity.result.contract.ActivityResultContracts;
import androidx.core.graphics.Insets;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowInsetsCompat;
import androidx.webkit.WebViewCompat;
import androidx.webkit.WebViewFeature;

import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.List;
import java.util.Scanner;

/** A full-screen browser that only opens Instagram. assets/filter.js decides what it shows. */
public class MainActivity extends ComponentActivity {

    // To open on your messages instead, use "https://www.instagram.com/direct/inbox/".
    private static final String START_PAGE = "https://www.instagram.com/";

    // True once Instagram shows a page or its login form.
    private static final String HAS_LOADED = "document.querySelector('main, form') !== null";

    private WebView web;
    private LoadingScreen loading;
    private boolean isOffline;
    private ValueCallback<Uri[]> waitingForFiles;
    private PermissionRequest waitingForMic;

    private final ActivityResultLauncher<Intent> filePicker = registerForActivityResult(
            new ActivityResultContracts.StartActivityForResult(),
            result -> {
                if (waitingForFiles == null) return;
                Uri[] files = result.getResultCode() == RESULT_OK ? pickedFiles(result.getData()) : null;
                waitingForFiles.onReceiveValue(files);
                waitingForFiles = null;
            });

    private final ActivityResultLauncher<String> micPermission = registerForActivityResult(
            new ActivityResultContracts.RequestPermission(),
            allowed -> {
                if (waitingForMic == null) return;
                if (allowed) {
                    waitingForMic.grant(new String[]{PermissionRequest.RESOURCE_AUDIO_CAPTURE});
                } else {
                    waitingForMic.deny();
                }
                waitingForMic = null;
            });

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        setTheme(R.style.AppTheme); // from here on, LaunchTheme has done its job
        super.onCreate(savedInstanceState);
        EdgeToEdge.enable(this);

        web = new WebView(this);
        FrameLayout screen = new FrameLayout(this);
        screen.addView(web);
        loading = new LoadingScreen(this);
        FrameLayout all = new FrameLayout(this);
        all.addView(screen);
        all.addView(loading);
        setContentView(all);

        stayClearOfBarsAndKeyboard(screen);
        setUpBrowser();
        setUpBackButton();
        web.loadUrl(START_PAGE);
        waitForInstagram(75);
    }

    /** Keeps the loading screen up until Instagram has something to show, or 15 seconds online. */
    private void waitForInstagram(int checksLeft) {
        if (isDestroyed()) return;
        web.evaluateJavascript(HAS_LOADED, hasLoaded -> {
            if ("true".equals(hasLoaded) || checksLeft == 0) {
                loading.finish();
            } else {
                int left = isOffline ? checksLeft : checksLeft - 1;
                loading.postDelayed(() -> waitForInstagram(left), 200);
            }
        });
    }

    @Override
    protected void onStart() {
        super.onStart();
        web.onResume();
    }

    @Override
    protected void onStop() {
        web.onPause(); // stops a playing story when you leave the app
        CookieManager.getInstance().flush(); // saves your login
        super.onStop();
    }

    @Override
    protected void onDestroy() {
        web.destroy();
        super.onDestroy();
    }

    private void setUpBrowser() {
        web.setBackgroundColor(Color.TRANSPARENT); // no white flash in dark mode

        WebSettings settings = web.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setMediaPlaybackRequiresUserGesture(false); // story videos start by themselves

        String filter = readAsset("filter.js");
        boolean canRunFirst = WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT);
        if (canRunFirst) {
            WebViewCompat.addDocumentStartJavaScript(
                    web, filter, Collections.singleton("https://www.instagram.com"));
        }

        web.setWebViewClient(new WebViewClient() {
            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                if (!request.isForMainFrame() || staysInside(request.getUrl())) return false;
                openOutside(request.getUrl());
                return true;
            }

            @Override
            public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
                // Android never asks the method above about forms sent with POST. 204 means "stay on this page".
                boolean isForm = request.isForMainFrame() && "POST".equals(request.getMethod());
                if (!isForm || staysInside(request.getUrl())) return null;
                return new WebResourceResponse("text/plain", "utf-8", 204, "No Content",
                        Collections.emptyMap(), new ByteArrayInputStream(new byte[0]));
            }

            @Override
            public void onPageFinished(WebView view, String url) {
                // Only for phones with a very old browser engine. The filter ignores a second run.
                if (!canRunFirst) view.evaluateJavascript(filter, null);
            }

            @Override
            public void onReceivedError(WebView view, WebResourceRequest request, WebResourceError error) {
                if (!request.isForMainFrame() || isFinishing()) return;
                isOffline = true;
                new AlertDialog.Builder(MainActivity.this)
                        .setMessage(R.string.no_connection)
                        .setPositiveButton(R.string.try_again, (dialog, which) -> {
                            isOffline = false;
                            view.reload();
                        })
                        .setCancelable(false)
                        .show();
            }
        });

        web.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onShowFileChooser(
                    WebView view, ValueCallback<Uri[]> callback, FileChooserParams params) {
                if (waitingForFiles != null) waitingForFiles.onReceiveValue(null);
                waitingForFiles = callback;
                try {
                    filePicker.launch(pickerFor(params));
                    return true;
                } catch (ActivityNotFoundException e) {
                    waitingForFiles = null;
                    return false;
                }
            }

            @Override
            public void onPermissionRequest(PermissionRequest request) {
                boolean wantsMic = Arrays.asList(request.getResources())
                        .contains(PermissionRequest.RESOURCE_AUDIO_CAPTURE);
                if (wantsMic && "www.instagram.com".equals(request.getOrigin().getHost())) {
                    waitingForMic = request;
                    micPermission.launch(Manifest.permission.RECORD_AUDIO);
                } else {
                    request.deny();
                }
            }
        });
    }

    /** Back goes to the previous page. On the first page it leaves the app but keeps it open. */
    private void setUpBackButton() {
        getOnBackPressedDispatcher().addCallback(this, new OnBackPressedCallback(true) {
            @Override
            public void handleOnBackPressed() {
                if (web.canGoBack()) web.goBack();
                else moveTaskToBack(true);
            }
        });
    }

    /** Without this, new Android versions draw the page under the clock and the keyboard. */
    private static void stayClearOfBarsAndKeyboard(View screen) {
        ViewCompat.setOnApplyWindowInsetsListener(screen, (view, insets) -> {
            int types = WindowInsetsCompat.Type.systemBars()
                    | WindowInsetsCompat.Type.displayCutout()
                    | WindowInsetsCompat.Type.ime();
            Insets space = insets.getInsets(types);
            view.setPadding(space.left, space.top, space.right, space.bottom);
            // Tell the web view this space is already handled, so it doesn't add it twice.
            return new WindowInsetsCompat.Builder(insets).setInsets(types, Insets.NONE).build();
        });
    }

    /**
     * Instagram stays in the app, and so do the Meta pages its login can pass through.
     * Links in chats go through l.instagram.com, so they open in the normal browser.
     */
    private static boolean staysInside(Uri uri) {
        String host = uri.getHost();
        if (host == null || !"https".equals(uri.getScheme())) return false;
        if (host.startsWith("l.") || host.startsWith("lm.")) return false;
        for (String site : new String[]{"instagram.com", "facebook.com", "meta.com"}) {
            if (host.equals(site) || host.endsWith("." + site)) return true;
        }
        return false;
    }

    private void openOutside(Uri uri) {
        String scheme = uri.getScheme();
        if (!"https".equals(scheme) && !"http".equals(scheme)) return; // "open in the app" links
        try {
            startActivity(new Intent(Intent.ACTION_VIEW, uri));
        } catch (ActivityNotFoundException ignored) {
            // No browser installed, so there is nowhere to open the link.
        }
    }

    private static Intent pickerFor(WebChromeClient.FileChooserParams params) {
        List<String> types = new ArrayList<>();
        for (String entry : params.getAcceptTypes()) {
            for (String type : entry.split(",")) {
                if (type.contains("/")) types.add(type.trim());
            }
        }
        if (types.isEmpty()) types.add("*/*");
        boolean several = params.getMode() == WebChromeClient.FileChooserParams.MODE_OPEN_MULTIPLE;
        return new Intent(Intent.ACTION_GET_CONTENT)
                .addCategory(Intent.CATEGORY_OPENABLE)
                .setType("*/*")
                .putExtra(Intent.EXTRA_MIME_TYPES, types.toArray(new String[0]))
                .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, several);
    }

    private static Uri[] pickedFiles(Intent data) {
        if (data == null) return null;
        List<Uri> files = new ArrayList<>();
        ClipData several = data.getClipData();
        if (several == null) files.add(data.getData());
        else for (int i = 0; i < several.getItemCount(); i++) files.add(several.getItemAt(i).getUri());
        // Any app can answer the picker. A file:// address could be one of this app's own private files.
        files.removeIf(file -> file == null || !"content".equals(file.getScheme()));
        return files.isEmpty() ? null : files.toArray(new Uri[0]);
    }

    private String readAsset(String name) {
        try (InputStream in = getAssets().open(name)) {
            return new Scanner(in, "UTF-8").useDelimiter("\\A").next();
        } catch (IOException e) {
            throw new UncheckedIOException(e);
        }
    }
}
