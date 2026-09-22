<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;

class {{_file_name_}} extends Model
{
    use HasFactory;

    protected $fillable = [
        {{_cursor_}}
    ];

    protected function casts(): array
    {
        return [];
    }
}
