<?php

return [
    'max_edge' => (int) env('PHOTO_MAX_EDGE', 1920),
    'webp_quality' => (int) env('PHOTO_WEBP_QUALITY', 78),
    'max_input_pixels' => (int) env('PHOTO_MAX_INPUT_PIXELS', 24000000),
];
