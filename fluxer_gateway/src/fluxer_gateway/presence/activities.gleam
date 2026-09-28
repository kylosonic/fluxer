// SPDX-License-Identifier: AGPL-3.0-or-later

import gleam/dynamic.{type Dynamic}
import gleam/dynamic/decode
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/string

const max_activities = 5

const max_text_codepoints = 128

const max_timestamp = 10_000_000_000_000

pub fn normalize(value: Dynamic) -> Dynamic {
  value
  |> decode.run(decode.list(decode.dynamic))
  |> result.unwrap([])
  |> list.flat_map(fn(value) {
    case normalize_activity(value) {
      Some(found) -> [found]
      None -> []
    }
  })
  |> list.take(max_activities)
  |> dynamic.array
}

fn normalize_activity(value: Dynamic) -> Option(Dynamic) {
  case text_field(value, "name") {
    None -> None
    Some(name) -> {
      let fields = [
        #(dynamic.string("name"), dynamic.string(name)),
        #(dynamic.string("type"), dynamic.int(activity_type(value))),
        ..optional_text_fields(value)
      ]
      case timestamps(value) {
        Some(found) ->
          Some(
            dynamic.properties([
              #(dynamic.string("timestamps"), found),
              ..fields
            ]),
          )
        None -> Some(dynamic.properties(fields))
      }
    }
  }
}

fn optional_text_fields(value: Dynamic) -> List(#(Dynamic, Dynamic)) {
  list.flat_map(["details", "state"], fn(name) {
    case text_field(value, name) {
      Some(found) -> [#(dynamic.string(name), dynamic.string(found))]
      None -> []
    }
  })
}

fn activity_type(value: Dynamic) -> Int {
  case field(value, "type") {
    Some(found) ->
      case decode.run(found, decode.int) {
        Ok(2) -> 2
        Ok(3) -> 3
        _ -> 0
      }
    None -> 0
  }
}

fn timestamps(value: Dynamic) -> Option(Dynamic) {
  case field(value, "timestamps") {
    None -> None
    Some(found) -> {
      let fields =
        list.flat_map(["start", "end"], fn(name) {
          case timestamp_field(found, name) {
            Some(found) -> [#(dynamic.string(name), dynamic.int(found))]
            None -> []
          }
        })
      case fields {
        [] -> None
        _ -> Some(dynamic.properties(fields))
      }
    }
  }
}

fn timestamp_field(value: Dynamic, name: String) -> Option(Int) {
  case field(value, name) {
    None -> None
    Some(found) ->
      case decode.run(found, decode.int) {
        Ok(ms) if ms > 0 && ms < max_timestamp -> Some(ms)
        _ -> None
      }
  }
}

fn text_field(value: Dynamic, name: String) -> Option(String) {
  case field(value, name) {
    None -> None
    Some(found) ->
      case decode.run(found, decode.string) |> option.from_result {
        None -> None
        Some(text) -> {
          let text = string.trim(text)
          case text == "", string.length(text) > max_text_codepoints {
            True, _ | _, True -> None
            False, False -> Some(text)
          }
        }
      }
  }
}

fn field(value: Dynamic, name: String) -> Option(Dynamic) {
  decode.run(value, decode.at([name], decode.dynamic))
  |> option.from_result
}
