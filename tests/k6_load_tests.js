import http from "k6/http";

export default function() {
//    let response = http.get("https://test-api.k6.io");
//    let response = http.get("https://telemetry-api.hydra.1e100.steelyard.ca/v1/ping");
//    let events = [
//        {"event_name": "server_heartbeat","server_id":"server9", "players_on_server":"999"},
//        {"event_name": "server_heartbeat","server_id":"server1", "players_on_server":"111"},
//        {"event_name": "server_heartbeat","server_id":"server2", "players_on_server":"222"},
//        {"event_name": "server_heartbeat","server_id":"server3", "players_on_server":"333"}
//    ];

//    let events = [
//        {
//          "timestamp": "2021-08-20T02:18:46.576Z",
//          "event_id": "4437f966-e747-4a3e-a5d6-af3f8e236123",
//          "player_name": "a fake name",
//          "seconds_remaining": "84",
//          "feedback": "some feedback",
//          "ending_ship_id": "a fake ship",
//          "respawn_counter": "84",
//          "client_game_end_timestamp": "2021-08-19T19:17:00Z",
//          "ending_condition": "won",
//          "cash_remaining": "84",
//          "activity_feed": [
//            "line 1",
//            "line 2"
//          ]
//        },
//        {
//          "timestamp": "2021-08-11T17:42:04.819Z",
//          "event_id": "9c129804-fa72-48f8-8d3a-1866c6deddaa",
//          "player_name": "a test event",
//          "seconds_remaining": "42",
//          "feedback": "some test feedback",
//          "ending_ship_id": "a test ship id",
//          "respawn_counter": "42",
//          "client_game_end_timestamp": "2021-08-11T04:20:00Z",
//          "ending_condition": "won",
//          "cash_remaining": "42",
//          "activity_feed": [
//            "a line",
//            "another line"
//          ]
//        },
//        {
//          "timestamp": "2021-08-20T02:18:46.576Z",
//          "event_id": "4437f966-e747-4a3e-a5d6-af3f8e236123",
//          "player_name": "a fake name",
//          "seconds_remaining": "84",
//          "feedback": "some feedback",
//          "ending_ship_id": "a fake ship",
//          "respawn_counter": "84",
//          "client_game_end_timestamp": "2021-08-19T19:17:00Z",
//          "ending_condition": "won",
//          "cash_remaining": "84",
//          "activity_feed": [
//            "line 1",
//            "line 2"
//          ]
//        },
//        {
//          "timestamp": "2021-08-11T17:42:04.819Z",
//          "event_id": "9c129804-fa72-48f8-8d3a-1866c6deddaa",
//          "player_name": "a test event",
//          "seconds_remaining": "42",
//          "feedback": "some test feedback",
//          "ending_ship_id": "a test ship id",
//          "respawn_counter": "42",
//          "client_game_end_timestamp": "2021-08-11T04:20:00Z",
//          "ending_condition": "won",
//          "cash_remaining": "42",
//          "activity_feed": [
//            "a line",
//            "another line"
//          ]
//        }
//
//    ];

    let events = [
        {"event_name": "tim_bit", "size": 12.56, "name": "green tim"},
        {"event_name": "tim_bit", "size": 12.56, "name": "yellow tim"},
        {"event_name": "tim_bit", "size": 12.56, "name": "blue tim"},
        {"event_name": "tim_bit", "size": 12.56, "name": "red tim"},
    ];


    let response = http.post(__ENV.HTTPS_ENDPOINT, JSON.stringify(events), {
        headers: { 'x-api-key': __ENV.API_KEY },
    });

    console.log(response.body);
};

