import http from "k6/http";

export default function() {
//    let events = [
//        {"event_name": "server_heartbeat","server_id":"server9", "players_on_server":"999"},
//        {"event_name": "server_heartbeat","server_id":"server1", "players_on_server":"111"},
//        {"event_name": "server_heartbeat","server_id":"server2", "players_on_server":"222"},
//        {"event_name": "server_heartbeat","server_id":"server3", "players_on_server":"333"}
//    ];

    let events = [
        {
          "player_name": "a fake name",
          "seconds_remaining": "84",
          "feedback": "some feedback",
          "ending_ship_id": "a fake ship",
          "respawn_counter": "84",
          "client_game_end_timestamp": "2021-08-19T19:17:00Z",
          "ending_condition": "won",
          "cash_remaining": "84"
        },
        {
          "player_name": "a test event",
          "seconds_remaining": "42",
          "feedback": "some test feedback",
          "ending_ship_id": "a test ship id",
          "respawn_counter": "42",
          "client_game_end_timestamp": "2021-08-11T04:20:00Z",
          "ending_condition": "won",
          "cash_remaining": "42"
        },
        {
          "player_name": "a fake name",
          "seconds_remaining": "84",
          "feedback": "some feedback",
          "ending_ship_id": "a fake ship",
          "respawn_counter": "84",
          "client_game_end_timestamp": "2021-08-19T19:17:00Z",
          "ending_condition": "won",
          "cash_remaining": "84"
        },
        {
          "player_name": "a test event",
          "seconds_remaining": "42",
          "feedback": "some test feedback",
          "ending_ship_id": "a test ship id",
          "respawn_counter": "42",
          "client_game_end_timestamp": "2021-08-11T04:20:00Z",
          "ending_condition": "won",
          "cash_remaining": "42"
        }

    ];

//    let events = [
//        {"event_name": "tim_bit", "size": 12.56, "name": "green tim"},
//        {"event_name": "tim_bit", "size": 12.56, "name": "yellow tim"},
//        {"event_name": "tim_bit", "size": 12.56, "name": "blue tim"},
//        {"event_name": "tim_bit", "size": 12.56, "name": "red tim"},
//    ];


    let response = http.post(__ENV.HTTPS_ENDPOINT, JSON.stringify(events), {
        headers: { 'x-api-key': __ENV.API_KEY },
    });

    console.log(response.body);
};

