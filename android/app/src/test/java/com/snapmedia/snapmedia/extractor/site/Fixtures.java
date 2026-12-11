package com.snapmedia.snapmedia.extractor.site;

import java.io.File;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;

/**
 * A saved page and where it came from.
 *
 * Layout, one directory per case:
 *
 *   android/app/src/test/resources/<site>/<case>/source.txt   line 1: the public URL it was fetched
 *                                                             line 2: the date it was fetched
 *   android/app/src/test/resources/<site>/<case>/page.html    the body, with cookies, session
 *                                                             headers, authorization tokens and
 *                                                             viewer data stripped
 *
 * A fixture that cannot say which URL it is a copy of is not usable in a test, so the loader
 * refuses it rather than letting a stale copy pass quietly.
 */
public final class Fixtures {

    private static final File ROOT = new File("android/app/src/test/resources");

    public final String site;
    public final String name;
    public final String sourceUrl;
    public final String fetchedOn;
    public final String body;

    private Fixtures(String site, String name, String sourceUrl, String fetchedOn, String body) {
        this.site = site;
        this.name = name;
        this.sourceUrl = sourceUrl;
        this.fetchedOn = fetchedOn;
        this.body = body;
    }

    public static Fixtures load(String site, String name) throws IOException {
        File dir = new File(new File(ROOT, site), name);
        File source = new File(dir, "source.txt");
        if (!source.isFile()) {
            throw new IOException("fixture " + site + "/" + name + " has no source.txt");
        }
        String[] lines = new String(Files.readAllBytes(source.toPath()), StandardCharsets.UTF_8)
                .split("\\r?\\n");
        String url = lines.length > 0 ? lines[0].trim() : "";
        String date = lines.length > 1 ? lines[1].trim() : "";
        if (url.length() == 0) {
            throw new IOException("fixture " + site + "/" + name + " has no source URL");
        }
        File page = new File(dir, "page.html");
        if (!page.isFile()) {
            page = new File(dir, "page.json");
        }
        if (!page.isFile()) {
            throw new IOException("fixture " + site + "/" + name + " has no page.html or page.json");
        }
        String body = new String(Files.readAllBytes(page.toPath()), StandardCharsets.UTF_8);
        return new Fixtures(site, name, url, date, body);
    }

    public static boolean exists(String site, String name) {
        return new File(new File(ROOT, site), name).isDirectory();
    }
}
