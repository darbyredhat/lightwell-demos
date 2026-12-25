package com.example.payments;

import java.io.IOException;
import java.io.InputStream;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Properties;

/**
 * Reports the versions of a few libraries as recorded in the running jar
 * (META-INF/maven/GROUP/ARTIFACT/pom.properties, kept by the shade plugin).
 * Lets a deployed pod show whether it runs a community build or a Lightwell build.
 */
public final class LibraryVersions {
    private static final String NOT_RECORDED = "not recorded in the jar";

    private static final List<String> REPORTED = List.of(
            "com.fasterxml.woodstox:woodstox-core",
            "org.json:json");

    private LibraryVersions() {}

    public static Map<String, String> reported() {
        Map<String, String> versions = new LinkedHashMap<>();
        for (String coordinates : REPORTED) {
            String[] parts = coordinates.split(":");
            versions.put(coordinates, versionOf(parts[0], parts[1]));
        }
        return versions;
    }

    private static String versionOf(String groupId, String artifactId) {
        String path = "/META-INF/maven/" + groupId + "/" + artifactId + "/pom.properties";
        try (InputStream in = LibraryVersions.class.getResourceAsStream(path)) {
            if (in == null) {
                return NOT_RECORDED;
            }
            Properties properties = new Properties();
            properties.load(in);
            return properties.getProperty("version", NOT_RECORDED);
        } catch (IOException e) {
            return NOT_RECORDED;
        }
    }
}
