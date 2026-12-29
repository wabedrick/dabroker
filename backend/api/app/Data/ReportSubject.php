<?php

namespace App\Data;

/** What a report is about, with a copy of what it said when it was reported. */
final readonly class ReportSubject
{
    public function __construct(
        public string $type,
        public int $id,
        public ?int $authorId,
        public string $title,
        public ?string $text,
        public string $publicId,
        public ?int $propertyId = null,
        public ?string $imageUrl = null,
    ) {}

    /** @return array<string, ?string> */
    public function snapshot(): array
    {
        return ['title' => $this->title, 'text' => $this->text, 'public_id' => $this->publicId, 'image_url' => $this->imageUrl];
    }
}
