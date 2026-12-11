package com.snapmedia.snapmedia;

import android.content.ClipData;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.text.TextUtils;
import android.view.View;
import android.widget.TextView;

import androidx.annotation.Nullable;
import androidx.appcompat.app.AppCompatActivity;
import androidx.recyclerview.widget.LinearLayoutManager;
import androidx.recyclerview.widget.RecyclerView;

import com.google.android.material.button.MaterialButton;

import java.util.ArrayList;
import java.util.List;

/**
 * The share target. Takes a link from any app, works out what it offers, shows a compact
 * quality picker, and starts the download in the background. The main app UI never opens.
 */
public class ShareReceiverActivity extends AppCompatActivity {

    public static final String EXTRA_LINK = "extra_link";

    /** Used by the paste screen: same picker, without leaving the app's own flow. */
    public static void open(android.content.Context context, String link) {
        Intent intent = new Intent(context, ShareReceiverActivity.class);
        intent.putExtra(EXTRA_LINK, link);
        context.startActivity(intent);
    }

    private View loadingBox;
    private TextView message;
    private TextView subtitle;
    private RecyclerView list;
    private final List<MediaItem> items = new ArrayList<>();
    private MediaAdapter adapter;

    @Override
    protected void onCreate(@Nullable Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setContentView(R.layout.activity_share_picker);

        loadingBox = findViewById(R.id.picker_loading_box);
        message = findViewById(R.id.picker_message);
        subtitle = findViewById(R.id.picker_subtitle);
        list = findViewById(R.id.picker_list);
        MaterialButton cancel = findViewById(R.id.picker_cancel);

        adapter = new MediaAdapter(items, new MediaAdapter.OnDownload() {
            @Override
            public void onDownload(MediaItem item) {
                // The progress, pause/cancel and finished-or-failed notification all live in a
                // notification, which Android 13+ hides until the user allows it. Ask now, when
                // there is a download to show, not when the picker opens on a link that may offer
                // nothing.
                DownloadNotifications.requestIfNeeded(ShareReceiverActivity.this);
                Downloader.enqueue(ShareReceiverActivity.this, item);
                finish();
            }
        });
        list.setLayoutManager(new LinearLayoutManager(this));
        list.setAdapter(adapter);

        cancel.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View view) {
                finish();
            }
        });

        final String link = linkFrom(getIntent());
        if (TextUtils.isEmpty(link)) {
            showError(getString(R.string.share_no_link));
            return;
        }
        subtitle.setText(FormatResolver.hostOf(link));

        FormatResolver.resolve(this, link, new FormatResolver.Callback() {
            @Override
            public void onResult(String title, List<MediaItem> found, String error) {
                loadingBox.setVisibility(View.GONE);
                if (found != null && !found.isEmpty()) {
                    items.clear();
                    items.addAll(found);
                    adapter.notifyDataSetChanged();
                    list.setVisibility(View.VISIBLE);
                } else {
                    showError(TextUtils.isEmpty(error) ? getString(R.string.share_nothing_found) : error);
                }
            }
        });
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions,
                                           int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        DownloadNotifications.explainIfDenied(this, requestCode, grantResults);
    }

    private void showError(String text) {
        loadingBox.setVisibility(View.GONE);
        list.setVisibility(View.GONE);
        message.setVisibility(View.VISIBLE);
        message.setText(text);
    }

    /**
     * Digs a link out of whatever the sending app put in the intent. Clients that hand a link
     * to an external downloader are not consistent: the URL can be the text, the subject, the
     * data URI, a clip item, or a custom extra such as "url".
     */
    private String linkFrom(Intent intent) {
        if (intent == null) {
            return "";
        }
        String direct = intent.getStringExtra(EXTRA_LINK);
        if (direct != null && isHttp(direct)) {
            return direct;
        }
        String found = PageMediaFinder.firstUrlIn(charSequence(intent, Intent.EXTRA_TEXT));
        if (!found.isEmpty()) {
            return found;
        }
        found = PageMediaFinder.firstUrlIn(charSequence(intent, Intent.EXTRA_SUBJECT));
        if (!found.isEmpty()) {
            return found;
        }
        Uri data = intent.getData();
        if (data != null && isHttp(data.toString())) {
            return data.toString();
        }
        String dataString = intent.getDataString();
        if (dataString != null && isHttp(dataString)) {
            return dataString;
        }
        ClipData clip = intent.getClipData();
        if (clip != null) {
            for (int i = 0; i < clip.getItemCount(); i++) {
                ClipData.Item item = clip.getItemAt(i);
                if (item.getUri() != null && isHttp(item.getUri().toString())) {
                    return item.getUri().toString();
                }
                CharSequence text = item.coerceToText(this);
                found = PageMediaFinder.firstUrlIn(text == null ? "" : text.toString());
                if (!found.isEmpty()) {
                    return found;
                }
            }
        }
        Bundle extras = intent.getExtras();
        if (extras != null) {
            for (String key : extras.keySet()) {
                Object value = extras.get(key);
                if (value instanceof CharSequence) {
                    found = PageMediaFinder.firstUrlIn(value.toString());
                    if (!found.isEmpty()) {
                        return found;
                    }
                }
            }
        }
        return "";
    }

    private String charSequence(Intent intent, String key) {
        CharSequence value = intent.getCharSequenceExtra(key);
        return value == null ? "" : value.toString();
    }

    private boolean isHttp(String value) {
        return value != null && (value.startsWith("http://") || value.startsWith("https://"));
    }
}
