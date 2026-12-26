//// Zero-dependency Local HTTP Dev Server written in Gleam!
//// Run with: `gleam run -m server`

import gleam/int
import gleam/io
import gleam/string

pub type HttpResponse {
  FileResponse(relative_path: String, content_type: String)
  NotFoundResponse(message: String)
}

@external(javascript, "./server_ffi.mjs", "start_http_server")
fn ffi_start_http_server(
  port: Int,
  router: fn(String) -> #(Int, String, String),
) -> Nil

pub fn main() -> Nil {
  let port = 3000
  io.println("==========================================================")
  io.println("  ★ Starlight Pipeworks — Gleam 1.19 Optical Synth Server")
  io.println("  URL: http://localhost:" <> int.to_string(port))
  io.println("==========================================================")
  ffi_start_http_server(port, route_request)
}

pub fn route_request(raw_url: String) -> #(Int, String, String) {
  let clean_path =
    raw_url
    |> strip_query
    |> normalize_path

  case is_safe_path(clean_path) {
    False -> #(403, "text/plain; charset=utf-8", "Forbidden")
    True -> {
      let target = case clean_path {
        "/" | "/index.html" -> "index.html"
        other -> string.drop_start(other, 1)
      }
      #(200, content_type_for(target), target)
    }
  }
}

fn strip_query(url: String) -> String {
  case string.split_once(url, "?") {
    Ok(#(path, _query)) -> path
    Error(_) -> url
  }
}

fn normalize_path(path: String) -> String {
  case string.starts_with(path, "/") {
    True -> path
    False -> "/" <> path
  }
}

fn is_safe_path(path: String) -> Bool {
  !string.contains(path, "..") && !string.contains(path, "\\")
}

pub fn content_type_for(path: String) -> String {
  case
    string.ends_with(path, ".html"),
    string.ends_with(path, ".mjs") || string.ends_with(path, ".js"),
    string.ends_with(path, ".css"),
    string.ends_with(path, ".json") || string.ends_with(path, ".map"),
    string.ends_with(path, ".svg")
  {
    True, _, _, _, _ -> "text/html; charset=utf-8"
    _, True, _, _, _ -> "text/javascript; charset=utf-8"
    _, _, True, _, _ -> "text/css; charset=utf-8"
    _, _, _, True, _ -> "application/json; charset=utf-8"
    _, _, _, _, True -> "image/svg+xml"
    _, _, _, _, _ -> "application/octet-stream"
  }
}
