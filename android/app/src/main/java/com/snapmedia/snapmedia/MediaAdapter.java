package com.snapmedia.snapmedia;

import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.recyclerview.widget.RecyclerView;

import com.google.android.material.button.MaterialButton;

import java.util.List;

/** Lists the media links found on the current page. */
public class MediaAdapter extends RecyclerView.Adapter<MediaAdapter.Holder> {

    public interface OnDownload {
        void onDownload(MediaItem item);
    }

    private final List<MediaItem> items;
    private final OnDownload listener;

    public MediaAdapter(List<MediaItem> items, OnDownload listener) {
        this.items = items;
        this.listener = listener;
    }

    static class Holder extends RecyclerView.ViewHolder {
        final TextView badge;
        final TextView title;
        final TextView meta;
        final MaterialButton download;

        Holder(View view) {
            super(view);
            badge = view.findViewById(R.id.media_badge);
            title = view.findViewById(R.id.media_title);
            meta = view.findViewById(R.id.media_meta);
            download = view.findViewById(R.id.media_btn_download);
        }
    }

    @NonNull
    @Override
    public Holder onCreateViewHolder(@NonNull ViewGroup parent, int viewType) {
        View view = LayoutInflater.from(parent.getContext()).inflate(R.layout.item_media, parent, false);
        return new Holder(view);
    }

    @Override
    public void onBindViewHolder(@NonNull Holder holder, int position) {
        final MediaItem item = items.get(position);
        holder.badge.setText(item.badge());
        holder.title.setText(item.title);
        holder.meta.setText(item.metaLine());
        holder.download.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View view) {
                if (listener != null) {
                    listener.onDownload(item);
                }
            }
        });
    }

    @Override
    public int getItemCount() {
        return items.size();
    }
}
