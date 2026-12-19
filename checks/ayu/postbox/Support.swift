// The Codable path never compares LMDB keys or resolves media resources.
// Keep these two unrelated Postbox dependencies out of the standalone target.
public struct MediaResourceId {}

func mdb_cmp_memn(_ lhs: UnsafeRawPointer, _ lhsCount: Int, _ rhs: UnsafeRawPointer, _ rhsCount: Int) -> Int32 {
    preconditionFailure("An Ayu preferences round trip should not access the database")
}
