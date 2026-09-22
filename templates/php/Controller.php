<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;

class {{_file_name_}} extends Controller
{
    public function index()
    {
        {{_cursor_}}
    }

    public function store(Request $request)
    {
        $dados = $request->validate([
            // 'nome' => 'required|string|max:255',
        ]);
    }

    public function show(string $id)
    {
    }

    public function update(Request $request, string $id)
    {
    }

    public function destroy(string $id)
    {
    }
}
