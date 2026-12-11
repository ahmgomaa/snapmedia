package com.snapmedia.snapmedia;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * One download, exactly as it survives an app restart: where it comes from, where the bytes are
 * going, which ranges are done, and why it stopped if it did. Serialised to the queue file, so
 * every field here has to round-trip.
 */
public final class DownloadTask {

    public static final int STATE_QUEUED = 0;
    public static final int STATE_RUNNING = 1;
    public static final int STATE_PAUSED = 2;
    public static final int STATE_SAVING = 3;
    public static final int STATE_DONE = 4;
    public static final int STATE_FAILED = 5;
    public static final int STATE_CANCELED = 6;

    public String id = "";
    public String url = "";
    public String pageUrl = "";
    public String title = "";
    public String mime = "";
    public String extension = "";
    /** Final file name inside Downloads/SnapMedia, unique against what is already there. */
    public String fileName = "";
    public Map<String, String> headers = new LinkedHashMap<>();

    public int state = STATE_QUEUED;
    public long totalBytes = -1L;
    public long doneBytes = 0L;
    /** Part file, in app storage, so a half-written file never sits in the public folder. */
    public String partPath = "";
    /**
     * A second stream to fetch and join with this one (a video-only stream plus its audio). Null
     * when the format already carries sound.
     */
    public DownloadTask audio;
    /**
     * The video-only stream of a task that is being muxed. Kept separate from the task itself so
     * the task's own totals are only ever the aggregate the user sees.
     */
    public DownloadTask video;
    /** HLS playlist this task downloads segment by segment. Empty for a plain file. */
    public String manifestUrl = "";
    /** Resolved segment URLs, in order, kept in the queue so a resume needs no re-parse. */
    public List<String> segmentUrls = new ArrayList<>();
    /** fMP4 initialisation segment that has to be written before the first media segment. */
    public String initUrl = "";
    /** How many segments are already in the part file. */
    public int segmentDone = 0;
    /** Byte length of the part file when the current segment started, for a clean pause. */
    public long segmentStartOffset = 0L;
    /** This task is the audio side of a stream (an HLS audio rendition or a DASH audio set). */
    public boolean audioTrackOnly = false;
    /** A sibling track carries the audio, so this one may be a video-only stream. */
    public boolean allowSplitAudio = false;
    /** True when this task's file is an intermediate that must never be published on its own. */
    public boolean temporary = false;
    /** Runtime only: the muxer publishes the finished file, not the transfer. */
    public transient boolean deferPublish = false;
    /** The pending MediaStore entry the bytes are written into on API 29+, so no copy is needed. */
    public String pendingUri = "";
    /** Where the finished file ended up: a file path on API < 29, a content URI on 29+. */
    public String savedPath = "";
    public String savedUri = "";

    public boolean probed = false;
    public boolean supportsRange = false;
    public String etag = "";
    public String lastModified = "";
    public int connections = 1;
    /** Height the picker asked for, used to choose an HLS variant. */
    public int height = 0;

    public List<SegmentPlan.Segment> segments = new ArrayList<>();

    public String errorCode = "";
    public String errorMessage = "";
    public int attempts = 0;

    public long createdAt = 0L;
    public long updatedAt = 0L;
    /** Runtime only: bytes per second as of the last progress tick. */
    public transient long bytesPerSecond = 0L;

    public DownloadTask() {
    }

    public boolean isActive() {
        return state == STATE_QUEUED || state == STATE_RUNNING || state == STATE_SAVING;
    }

    public boolean isFinished() {
        return state == STATE_DONE || state == STATE_FAILED || state == STATE_CANCELED;
    }

    public boolean isResumable() {
        return state == STATE_PAUSED || state == STATE_FAILED;
    }

    public String displayName() {
        if (fileName != null && fileName.length() > 0) {
            return fileName;
        }
        if (title != null && title.length() > 0) {
            return title;
        }
        return "download";
    }

    public int percent() {
        if (totalBytes <= 0) {
            return 0;
        }
        long done = Math.min(doneBytes, totalBytes);
        return (int) Math.min(100, (done * 100L) / totalBytes);
    }

    public long remainingBytes() {
        if (totalBytes <= 0) {
            return -1L;
        }
        return Math.max(0, totalBytes - doneBytes);
    }

    public void fail(String code, String message) {
        state = STATE_FAILED;
        errorCode = code == null ? "" : code;
        errorMessage = message == null ? "" : message;
        bytesPerSecond = 0L;
        updatedAt = System.currentTimeMillis();
    }

    public void requeue() {
        state = STATE_QUEUED;
        errorCode = "";
        errorMessage = "";
        bytesPerSecond = 0L;
        updatedAt = System.currentTimeMillis();
    }

    public JSONObject toJson() throws JSONException {
        JSONObject object = new JSONObject();
        object.put("id", id);
        object.put("url", url);
        object.put("pageUrl", pageUrl);
        object.put("title", title);
        object.put("mime", mime);
        object.put("extension", extension);
        object.put("fileName", fileName);
        JSONObject headerObject = new JSONObject();
        for (Map.Entry<String, String> entry : headers.entrySet()) {
            headerObject.put(entry.getKey(), entry.getValue());
        }
        object.put("headers", headerObject);
        object.put("state", state);
        object.put("totalBytes", totalBytes);
        object.put("doneBytes", doneBytes);
        object.put("partPath", partPath);
        if (audio != null) {
            object.put("audio", audio.toJson());
        }
        if (video != null) {
            object.put("video", video.toJson());
        }
        object.put("manifestUrl", manifestUrl);
        if (state != STATE_DONE && state != STATE_CANCELED) {
            // A finished task needs no segment list, and keeping thousands of URLs is what makes
            // the queue file grow past what the reader accepts.
            JSONArray segmentArray = new JSONArray();
            for (String segment : segmentUrls) {
                segmentArray.put(segment);
            }
            object.put("segmentUrls", segmentArray);
        }
        object.put("initUrl", initUrl);
        object.put("segmentDone", segmentDone);
        object.put("segmentStartOffset", segmentStartOffset);
        object.put("audioTrackOnly", audioTrackOnly);
        object.put("allowSplitAudio", allowSplitAudio);
        object.put("temporary", temporary);
        object.put("pendingUri", pendingUri);
        object.put("savedPath", savedPath);
        object.put("savedUri", savedUri);
        object.put("probed", probed);
        object.put("supportsRange", supportsRange);
        object.put("etag", etag);
        object.put("lastModified", lastModified);
        object.put("connections", connections);
        object.put("height", height);
        JSONArray array = new JSONArray();
        for (SegmentPlan.Segment segment : segments) {
            JSONObject entry = new JSONObject();
            entry.put("start", segment.start);
            entry.put("end", segment.end);
            entry.put("done", segment.done);
            array.put(entry);
        }
        object.put("segments", array);
        object.put("errorCode", errorCode);
        object.put("errorMessage", errorMessage);
        object.put("attempts", attempts);
        object.put("createdAt", createdAt);
        object.put("updatedAt", updatedAt);
        return object;
    }

    public static DownloadTask fromJson(JSONObject object) {
        DownloadTask task = new DownloadTask();
        task.id = object.optString("id", "");
        task.url = object.optString("url", "");
        task.pageUrl = object.optString("pageUrl", "");
        task.title = object.optString("title", "");
        task.mime = object.optString("mime", "");
        task.extension = object.optString("extension", "");
        task.fileName = object.optString("fileName", "");
        JSONObject headerObject = object.optJSONObject("headers");
        if (headerObject != null) {
            java.util.Iterator<String> keys = headerObject.keys();
            while (keys.hasNext()) {
                String key = keys.next();
                task.headers.put(key, headerObject.optString(key, ""));
            }
        }
        task.state = object.optInt("state", STATE_QUEUED);
        task.totalBytes = object.optLong("totalBytes", -1L);
        task.doneBytes = object.optLong("doneBytes", 0L);
        task.partPath = object.optString("partPath", "");
        JSONObject videoObject = object.optJSONObject("video");
        if (videoObject != null) {
            task.video = DownloadTask.fromJson(videoObject);
            task.video.video = null;
            task.video.audio = null;
        }
        JSONObject audioObject = object.optJSONObject("audio");
        if (audioObject != null) {
            task.audio = DownloadTask.fromJson(audioObject);
            task.audio.audio = null;
        }
        task.manifestUrl = object.optString("manifestUrl", "");
        JSONArray segmentArray = object.optJSONArray("segmentUrls");
        if (segmentArray != null) {
            for (int i = 0; i < segmentArray.length(); i++) {
                String uri = segmentArray.optString(i, "");
                if (uri.length() > 0) {
                    task.segmentUrls.add(uri);
                }
            }
        }
        task.initUrl = object.optString("initUrl", "");
        task.segmentDone = object.optInt("segmentDone", 0);
        task.segmentStartOffset = object.optLong("segmentStartOffset", 0L);
        task.audioTrackOnly = object.optBoolean("audioTrackOnly", false);
        task.allowSplitAudio = object.optBoolean("allowSplitAudio", false);
        task.temporary = object.optBoolean("temporary", false);
        task.pendingUri = object.optString("pendingUri", "");
        task.savedPath = object.optString("savedPath", "");
        task.savedUri = object.optString("savedUri", "");
        task.probed = object.optBoolean("probed", false);
        task.supportsRange = object.optBoolean("supportsRange", false);
        task.etag = object.optString("etag", "");
        task.lastModified = object.optString("lastModified", "");
        task.connections = object.optInt("connections", 1);
        task.height = object.optInt("height", 0);
        JSONArray array = object.optJSONArray("segments");
        if (array != null) {
            for (int i = 0; i < array.length(); i++) {
                JSONObject entry = array.optJSONObject(i);
                if (entry == null) {
                    continue;
                }
                task.segments.add(new SegmentPlan.Segment(
                        entry.optLong("start", 0L),
                        entry.optLong("end", -1L),
                        entry.optLong("done", 0L)));
            }
        }
        task.errorCode = object.optString("errorCode", "");
        task.errorMessage = object.optString("errorMessage", "");
        task.attempts = object.optInt("attempts", 0);
        task.createdAt = object.optLong("createdAt", 0L);
        task.updatedAt = object.optLong("updatedAt", 0L);
        return task;
    }
}
