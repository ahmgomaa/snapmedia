package com.snapmedia.snapmedia.site;

import java.io.File;

/** The few assertions these tests need, counted so a run ends with one number. */
final class Checks {

    private final File fixtures;
    private int count = 0;

    Checks(File fixtures) {
        this.fixtures = fixtures;
    }

    File fixture(String name) {
        File file = new File(fixtures, name);
        if (!file.isFile()) {
            throw new AssertionError("missing fixture " + file.getAbsolutePath());
        }
        return file;
    }

    void check(boolean condition, String what) {
        count++;
        if (!condition) {
            throw new AssertionError("failed: " + what);
        }
    }

    void equal(Object expected, Object actual, String what) {
        count++;
        if (expected == null ? actual != null : !expected.equals(actual)) {
            throw new AssertionError("failed: " + what + " (expected " + expected + ", got "
                    + actual + ")");
        }
    }

    void done(String site) {
        System.out.println("OK: " + site + ", " + count + " checks passed");
    }
}
