package com.example.demo_app_diem_danh;

import androidx.annotation.NonNull;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.android.RenderMode;

public class MainActivity extends FlutterActivity {
    @NonNull
    @Override
    public RenderMode getRenderMode() {
        return RenderMode.texture;
    }
}
