package com.yunkss.efsecure.web;

import javax.servlet.ReadListener;
import javax.servlet.ServletInputStream;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpServletRequestWrapper;
import java.io.BufferedReader;
import java.io.ByteArrayInputStream;
import java.io.InputStreamReader;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Enumeration;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * 解密后的请求:请求体替换为明文,content-type还原为客户端原始类型;
 * 普通表单(application/x-www-form-urlencoded)会解析到 getParameter 中,@RequestParam 可直接使用
 *
 * @author csx
 */
public class DecryptedRequestWrapper extends HttpServletRequestWrapper {
    private final byte[] body;
    private final String contentType;
    private final Map<String, String[]> parameters;

    public DecryptedRequestWrapper(HttpServletRequest request, byte[] body, String contentType) {
        super(request);
        this.body = body;
        this.contentType = contentType;
        this.parameters = buildParameters(request, body, contentType);
    }

    private static Map<String, String[]> buildParameters(HttpServletRequest request, byte[] body, String contentType) {
        Map<String, List<String>> merged = new LinkedHashMap<>();
        //1.URL上的参数
        request.getParameterMap().forEach((k, v) -> {
            List<String> list = merged.computeIfAbsent(k, key -> new ArrayList<>());
            Collections.addAll(list, v);
        });
        //2.解密后的普通表单参数
        if (contentType != null && contentType.toLowerCase().startsWith("application/x-www-form-urlencoded")
                && body.length > 0) {
            for (String pair : new String(body, StandardCharsets.UTF_8).split("&")) {
                if (pair.isEmpty()) {
                    continue;
                }
                int idx = pair.indexOf('=');
                String key = decode(idx >= 0 ? pair.substring(0, idx) : pair);
                String value = idx >= 0 ? decode(pair.substring(idx + 1)) : "";
                merged.computeIfAbsent(key, k -> new ArrayList<>()).add(value);
            }
        }
        Map<String, String[]> result = new LinkedHashMap<>();
        merged.forEach((k, v) -> result.put(k, v.toArray(new String[0])));
        return result;
    }

    private static String decode(String value) {
        return URLDecoder.decode(value, StandardCharsets.UTF_8);
    }

    @Override
    public ServletInputStream getInputStream() {
        ByteArrayInputStream input = new ByteArrayInputStream(body);
        return new ServletInputStream() {
            @Override
            public boolean isFinished() {
                return input.available() == 0;
            }

            @Override
            public boolean isReady() {
                return true;
            }

            @Override
            public void setReadListener(ReadListener readListener) {
                throw new UnsupportedOperationException();
            }

            @Override
            public int read() {
                return input.read();
            }
        };
    }

    @Override
    public BufferedReader getReader() {
        return new BufferedReader(new InputStreamReader(getInputStream(), StandardCharsets.UTF_8));
    }

    @Override
    public String getContentType() {
        return contentType;
    }

    @Override
    public String getHeader(String name) {
        if ("content-type".equalsIgnoreCase(name)) {
            return contentType;
        }
        if ("content-length".equalsIgnoreCase(name)) {
            return String.valueOf(body.length);
        }
        return super.getHeader(name);
    }

    @Override
    public Enumeration<String> getHeaders(String name) {
        if ("content-type".equalsIgnoreCase(name) || "content-length".equalsIgnoreCase(name)) {
            String value = getHeader(name);
            return Collections.enumeration(value == null ? Collections.emptyList() : Collections.singletonList(value));
        }
        return super.getHeaders(name);
    }

    @Override
    public int getContentLength() {
        return body.length;
    }

    @Override
    public long getContentLengthLong() {
        return body.length;
    }

    @Override
    public String getCharacterEncoding() {
        return StandardCharsets.UTF_8.name();
    }

    @Override
    public String getParameter(String name) {
        String[] values = parameters.get(name);
        return values == null || values.length == 0 ? null : values[0];
    }

    @Override
    public Map<String, String[]> getParameterMap() {
        return Collections.unmodifiableMap(parameters);
    }

    @Override
    public Enumeration<String> getParameterNames() {
        return Collections.enumeration(parameters.keySet());
    }

    @Override
    public String[] getParameterValues(String name) {
        return parameters.get(name);
    }
}
