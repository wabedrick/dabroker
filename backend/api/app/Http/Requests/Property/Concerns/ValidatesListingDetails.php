<?php

namespace App\Http\Requests\Property\Concerns;

use App\Models\Property;
use App\Support\PropertyListingForm;
use Illuminate\Validation\Rule;

trait ValidatesListingDetails
{
    private bool $requireListingDetails = true;

    protected function prepareForValidation(): void
    {
        $property = $this->route('property');
        $property = $property instanceof Property ? $property : null;
        if (! $property && ! $this->exists('currency')) {
            $this->merge(['currency' => 'UGX']);
        }
        $existing = $property?->metadata ?? [];
        $incoming = $this->input('metadata', []);
        $type = $this->input('type', $property?->type ?? 'house');
        $category = $this->input('category', $property?->category ?? 'sale');
        if (! is_string($type) || ! is_string($category) || ($incoming !== null && ! is_array($incoming))) {
            return; // Keep invalid input intact so normal validation can reject it.
        }

        $changed = $property && ($type !== $property->type || $category !== $property->category);
        $hasDetails = is_array($incoming) && (array_intersect(array_keys($incoming), array_keys(PropertyListingForm::DETAILS))
            || ($incoming['listing_form_version'] ?? null) === 2 || ($incoming['listing_form_version'] ?? null) === '2');
        $this->requireListingDetails = ! $property || $changed || $hasDetails || ($category === 'rent' && $this->exists('price')) || (($existing['listing_form_version'] ?? null) === 2 && $this->has('metadata'));
        if ($property && $this->exists('size') && ! $this->exists('size_unit')) {
            $this->merge(['size_unit' => $property->size_unit]);
        }
        if ($this->requireListingDetails && $property) {
            // A classification change must not carry forward missing legacy pricing/area.
            foreach (['price', 'currency', 'size', 'size_unit', 'city', 'country'] as $field) {
                if (! $this->exists($field)) {
                    $this->merge([$field => $property->{$field}]);
                }
            }
            if (in_array($type, ['bank_property', 'rental'], true)) {
                $this->merge(['category' => $category]);
            }
        }
        if ($this->requireListingDetails || $this->has('metadata')) {
            $metadata = PropertyListingForm::cleanMetadata($type, $category, array_replace($existing, $incoming ?? []));
            if ($this->requireListingDetails) {
                if ($category === 'rent' && ! array_key_exists('rent_period', $metadata)) {
                    $metadata['rent_period'] = 'monthly';
                }
                $metadata['listing_form_version'] = 2;
            }
            $this->merge(['metadata' => $metadata]);
        }
        if ($this->requireListingDetails) {
            if (PropertyListingForm::assetType($type, $this->input('metadata', [])) === 'land') {
                $this->merge(['house_age' => null]);
            }
            if ($category === 'sale') {
                $this->merge(['available_from' => null]);
            }
        }
    }

    public function withValidator(\Illuminate\Validation\Validator $validator): void
    {
        // Metadata also contains custom contact/integration fields. Active managed
        // fields are validated below; hidden managed fields were removed above.
        $validator->excludeUnvalidatedArrayKeys = false;
    }

    protected function listingDetailRules(): array
    {
        $property = $this->route('property');
        $property = $property instanceof Property ? $property : null;
        $type = $this->input('type', $property?->type ?? 'house');
        $category = $this->input('category', $property?->category ?? 'sale');
        $metadata = $this->input('metadata', $property?->metadata ?? []);
        if (! is_string($type) || ! is_string($category) || ! is_array($metadata)) {
            return [];
        }
        $isLand = PropertyListingForm::assetType($type, $metadata) === 'land';
        $rules = [
            'size' => [Rule::requiredIf($isLand && ($this->requireListingDetails || $this->exists('size'))), 'nullable', 'numeric', 'gt:0'],
            'size_unit' => [Rule::requiredIf($this->filled('size') || ($isLand && $this->requireListingDetails)), 'nullable', 'in:sqm,sqft,acres,hectares'],
            'metadata.listing_form_version' => ['sometimes', 'integer', 'in:2'],
        ];
        foreach (PropertyListingForm::fields($type, $category, $metadata) as $field => $required) {
            $rules['metadata.'.$field] = [
                Rule::requiredIf($required && $this->requireListingDetails), 'nullable',
                ...PropertyListingForm::DETAILS[$field],
            ];
        }
        $asset = PropertyListingForm::assetType($type, $metadata);
        if (in_array($asset, ['house', 'hostel'], true) && isset($rules['metadata.bathrooms'])) {
            $rules['metadata.bathrooms'][] = 'min:1';
        }
        if (in_array($asset, ['apartment', 'studio', 'rental'], true)) {
            $rules['metadata.bathrooms'][] = 'min:1';
        }
        if ($asset === 'house') {
            $rules['metadata.bedrooms'][] = 'min:1';
        }
        if ($this->requireListingDetails && ($type === 'bank_property' || $type === 'rental')) {
            $rules['category'] = ['required', Rule::in([$type === 'bank_property' ? 'sale' : 'rent'])];
        }

        return $rules;
    }
}
