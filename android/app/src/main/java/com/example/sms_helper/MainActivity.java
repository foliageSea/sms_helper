package com.example.sms_helper;

import android.Manifest;
import android.database.Cursor;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.Telephony;
import android.content.pm.PackageManager;

import androidx.annotation.NonNull;
import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

public class MainActivity extends FlutterActivity {
    private static final String CHANNEL = "com.example.sms_helper/sms";
    private static final int REQ_CODE_SMS_PERMS = 1001;
    private MethodChannel.Result pendingPermissionResult;

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL)
                .setMethodCallHandler(this::onMethodCall);
    }

    private void onMethodCall(MethodCall call, MethodChannel.Result result) {
        switch (call.method) {
            case "hasPermissions":
                result.success(getPermissionsState());
                break;
            case "requestPermissions":
                requestPermissions(result);
                break;
            case "listSms":
                listSms(call, result);
                break;
            case "sendSms":
                sendSms(call, result);
                break;
            default:
                result.notImplemented();
        }
    }

    private Map<String, Boolean> getPermissionsState() {
        boolean read = ContextCompat.checkSelfPermission(this, Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED;
        boolean send = ContextCompat.checkSelfPermission(this, Manifest.permission.SEND_SMS) == PackageManager.PERMISSION_GRANTED;
        Map<String, Boolean> map = new HashMap<>();
        map.put("readSms", read);
        map.put("sendSms", send);
        return map;
    }

    private void requestPermissions(MethodChannel.Result result) {
        List<String> perms = new ArrayList<>();
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_SMS) != PackageManager.PERMISSION_GRANTED) {
            perms.add(Manifest.permission.READ_SMS);
        }
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.SEND_SMS) != PackageManager.PERMISSION_GRANTED) {
            perms.add(Manifest.permission.SEND_SMS);
        }
        if (perms.isEmpty()) {
            result.success(getPermissionsState());
            return;
        }
        pendingPermissionResult = result;
        ActivityCompat.requestPermissions(this, perms.toArray(new String[0]), REQ_CODE_SMS_PERMS);
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, @NonNull String[] permissions, @NonNull int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        if (requestCode == REQ_CODE_SMS_PERMS && pendingPermissionResult != null) {
            Map<String, Boolean> state = getPermissionsState();
            pendingPermissionResult.success(state);
            pendingPermissionResult = null;
        }
    }

    private void listSms(MethodCall call, MethodChannel.Result result) {
        Object argsObj = call.arguments;
        String box = null;
        String addressFilter = null;
        String query = null;
        int typeValue = 1;
        if (argsObj instanceof Map) {
            Map<?, ?> args = (Map<?, ?>) argsObj;
            Object b = args.get("box");
            if (b instanceof String) box = (String) b;
            Object a = args.get("address");
            if (a instanceof String) addressFilter = (String) a;
            Object q = args.get("query");
            if (q instanceof String) query = (String) q;
        }
        if (box == null) box = "inbox";
        if ("sent".equalsIgnoreCase(box)) typeValue = 2;
        else if ("draft".equalsIgnoreCase(box)) typeValue = 3;
        else typeValue = 1;

        if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_SMS) != PackageManager.PERMISSION_GRANTED) {
            result.error("NO_PERMISSION", "READ_SMS not granted", null);
            return;
        }

        Uri uri = Telephony.Sms.CONTENT_URI;
        String selection = "type=?";
        List<String> selArgs = new ArrayList<>();
        selArgs.add(String.valueOf(typeValue));
        if (addressFilter != null && !addressFilter.isEmpty()) {
            selection += " AND address=?";
            selArgs.add(addressFilter);
        }
        if (query != null && !query.isEmpty()) {
            selection += " AND body LIKE ?";
            selArgs.add("%" + query + "%");
        }

        String[] projection = new String[]{"_id", "address", "body", "date", "read", "type"};
        Cursor cursor = getContentResolver().query(uri, projection, selection, selArgs.toArray(new String[0]), "date DESC");
        List<Map<String, Object>> list = new ArrayList<>();
        if (cursor != null) {
            try {
                while (cursor.moveToNext()) {
                    Map<String, Object> item = new HashMap<>();
                    item.put("id", cursor.getString(cursor.getColumnIndexOrThrow("_id")));
                    item.put("address", cursor.getString(cursor.getColumnIndexOrThrow("address")));
                    item.put("body", cursor.getString(cursor.getColumnIndexOrThrow("body")));
                    item.put("date", cursor.getLong(cursor.getColumnIndexOrThrow("date")));
                    item.put("read", cursor.getInt(cursor.getColumnIndexOrThrow("read")));
                    item.put("type", cursor.getInt(cursor.getColumnIndexOrThrow("type")));
                    list.add(item);
                }
            } finally {
                cursor.close();
            }
        }
        result.success(list);
    }

    private void sendSms(MethodCall call, MethodChannel.Result result) {
        Object argsObj = call.arguments;
        String address = null;
        String body = null;
        if (argsObj instanceof Map) {
            Map<?, ?> args = (Map<?, ?>) argsObj;
            Object a = args.get("address");
            if (a instanceof String) address = (String) a;
            Object b = args.get("body");
            if (b instanceof String) body = (String) b;
        }
        if (address == null || address.isEmpty() || body == null || body.isEmpty()) {
            result.error("INVALID_ARGS", "address/body required", null);
            return;
        }
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.SEND_SMS) != PackageManager.PERMISSION_GRANTED) {
            result.error("NO_PERMISSION", "SEND_SMS not granted", null);
            return;
        }
        try {
            android.telephony.SmsManager sms = android.telephony.SmsManager.getDefault();
            ArrayList<String> parts = sms.divideMessage(body);
            if (parts != null && parts.size() > 1) {
                sms.sendMultipartTextMessage(address, null, parts, null, null);
            } else {
                sms.sendTextMessage(address, null, body, null, null);
            }
            Map<String, Object> resp = new HashMap<>();
            resp.put("success", true);
            result.success(resp);
        } catch (Exception e) {
            result.error("SEND_FAILED", e.getMessage(), null);
        }
    }
}
