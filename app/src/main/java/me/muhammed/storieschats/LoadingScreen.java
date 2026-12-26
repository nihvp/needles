package me.muhammed.storieschats;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PathMeasure;
import android.graphics.drawable.Drawable;
import android.text.Layout;
import android.text.StaticLayout;
import android.text.TextPaint;
import android.util.TypedValue;
import android.view.View;
import android.view.ViewGroup;
import android.view.animation.AnimationUtils;

import androidx.core.graphics.Insets;
import androidx.core.view.ViewCompat;
import androidx.core.view.WindowInsetsCompat;

/**
 * Covers the app until Instagram has loaded: two needles and a thread that make an N.
 * LoadingScreen.swift draws the same thing on the iPhone, with the same numbers.
 */
final class LoadingScreen extends View {

    private static final float SEWING_SECONDS = 1.1f;

    private final float dp = getResources().getDisplayMetrics().density;
    private final int background = getContext().getColor(R.color.brand_background);
    private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint line = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path needle = needle();
    private final Path thread = new Path();
    private final Path sewnPart = new Path();
    private final PathMeasure measure = new PathMeasure();
    private final Drawable name = getContext().getDrawable(R.drawable.wordmark);
    private final StaticLayout note;
    private long start;

    LoadingScreen(Context context) {
        super(context);
        int ink = context.getColor(R.color.brand_ink);
        fill.setColor(ink);
        line.setColor(ink);
        line.setStyle(Paint.Style.STROKE);
        line.setStrokeWidth(6.4f);
        line.setStrokeCap(Paint.Cap.ROUND);

        String text = context.getString(R.string.loading_note);
        TextPaint small = new TextPaint(Paint.ANTI_ALIAS_FLAG);
        small.setColor(ink);
        small.setAlpha(194); // 76%
        small.setTextSize(TypedValue.applyDimension(
                TypedValue.COMPLEX_UNIT_SP, 11, getResources().getDisplayMetrics()));
        note = StaticLayout.Builder.obtain(text, 0, text.length(), small, Math.round(200 * dp))
                .setAlignment(Layout.Alignment.ALIGN_CENTER)
                .build();

        setContentDescription(context.getString(R.string.app_name) + ". " + text);
        setClickable(true); // so touches don't reach the page underneath
    }

    /** Fades away and uncovers Instagram. */
    void finish() {
        animate().alpha(0).setDuration(250)
                .withEndAction(() -> ((ViewGroup) getParent()).removeView(this));
    }

    @Override
    protected void onDraw(Canvas canvas) {
        long now = AnimationUtils.currentAnimationTimeMillis();
        if (start == 0) start = now;
        boolean moves = ValueAnimator.areAnimatorsEnabled(); // off if the phone is set to remove animations
        float seconds = moves ? (now - start) / 1000f : SEWING_SECONDS;

        // Drawn for the 402 x 781 dp between the bars of a phone, then scaled to fit.
        Insets bars = barsAround();
        float space = getHeight() - bars.top - bars.bottom;
        float scale = Math.min(1.25f * dp, Math.min(getWidth() / 402f, space / 781f));
        float centerX = getWidth() / 2f;
        float centerY = bars.top + space / 2 - 51.5f * scale;

        canvas.drawColor(background);
        canvas.save();
        canvas.translate(centerX, centerY);
        canvas.scale(scale, scale);
        drawThread(canvas, seconds);
        drawNeedle(canvas);
        canvas.save();
        canvas.rotate(180); // the right needle is the left one turned around
        drawNeedle(canvas);
        canvas.restore();
        canvas.translate(-107, 234.55f);
        name.setBounds(0, 0, 136, 30);
        name.draw(canvas);
        canvas.restore();

        // The note is centered at the bottom.
        canvas.save();
        float bottom = Math.max(bars.bottom, 20 * dp);
        canvas.translate(centerX - note.getWidth() / 2f, getHeight() - bottom - note.getHeight());
        note.draw(canvas);
        canvas.restore();

        if (moves) postInvalidateOnAnimation();
    }

    /** The thread is sewn in once, then sways until Instagram has loaded. */
    private void drawThread(Canvas canvas, float seconds) {
        float part = Math.min(1, seconds / SEWING_SECONDS);
        float sewn = part * part * (3 - 2 * part);
        float swaying = Math.max(0, seconds - SEWING_SECONDS);
        float pull = (1 - (float) Math.cos(swaying * 1.4)) / 2;
        float x = 24 - 26 * pull;
        float y = 218 - 17 * pull;

        thread.rewind();
        thread.moveTo(-141, -253);
        thread.cubicTo(x, -y, -x, y, 141, 253);
        measure.setPath(thread, false);
        sewnPart.rewind();
        measure.getSegment(0, measure.getLength() * sewn, sewnPart, true);
        canvas.drawPath(sewnPart, line);
    }

    private void drawNeedle(Canvas canvas) {
        canvas.save();
        canvas.translate(-134, -332);
        canvas.drawPath(needle, fill);
        canvas.restore();
    }

    /** One needle, pointing down from 0,0, with its eye cut out. */
    private static Path needle() {
        float[][] curves = {
                {7.46f, 0, 13.5f, 7.86f, 13.5f, 17.55f}, // head
                {13.5f, 122.4f, 8.6f, 114.3f, 8.6f, 219.1f}, // neck
                {8.6f, 234.6f, 8.6f, 250.1f, 8.6f, 265.6f}, // body
                {8.6f, 484.7f, 3.44f, 560.4f, 0, 664}, // point
                {-3.44f, 560.4f, -8.6f, 484.7f, -8.6f, 265.6f}, // and back up the other side
                {-8.6f, 250.1f, -8.6f, 234.6f, -8.6f, 219.1f},
                {-8.6f, 114.3f, -13.5f, 122.4f, -13.5f, 17.55f},
                {-13.5f, 7.86f, -7.46f, 0, 0, 0},
        };
        Path path = new Path();
        path.setFillType(Path.FillType.EVEN_ODD);
        path.moveTo(0, 0);
        for (float[] c : curves) path.cubicTo(c[0], c[1], c[2], c[3], c[4], c[5]);
        path.close();
        path.addRoundRect(-4.7f, 23, 4.7f, 138, 4.7f, 4.7f, Path.Direction.CW);
        return path;
    }

    private Insets barsAround() {
        WindowInsetsCompat insets = ViewCompat.getRootWindowInsets(this);
        int types = WindowInsetsCompat.Type.systemBars() | WindowInsetsCompat.Type.displayCutout();
        return insets == null ? Insets.NONE : insets.getInsets(types);
    }
}
