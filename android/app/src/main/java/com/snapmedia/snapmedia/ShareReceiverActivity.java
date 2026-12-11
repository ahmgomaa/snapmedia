package com.snapmedia.snapmedia;

import android.content.Intent;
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
 *
 * <p>The link itself is found by {@link IntentLinks}, the same parser the deep-link entry point
 * uses, so a link shared to the app and a link opened with it are read the same way.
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

        final String link = IntentLinks.from(this, getIntent(), EXTRA_LINK);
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
}
